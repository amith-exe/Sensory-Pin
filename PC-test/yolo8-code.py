"""
=============================================================================
SENSORY-PIN: ASSISTIVE WEARABLE NAVIGATION SYSTEM FOR DEAF-BLIND USERS
=============================================================================
Combines:
  1. ESP32-S3 Dual-Core Hardware Streamer (Core 0: ToF LiDAR, Core 1: Camera)
  2. OV2640 Visual Stream (QVGA 320x240 @ 921600 baud)
  3. ST VL53L5CX 8x8 Multizone Time-of-Flight LiDAR Depth Sensor
  4. PC-side YOLOv8 Nano Object Classifier with Assistive Distance HUD
=============================================================================
"""

import time
import cv2
import numpy as np
import serial
import serial.tools.list_ports
from ultralytics import YOLO

# ==========================================
# Configuration
# ==========================================
BAUD = 921600
IMG_SIZE = 320
MODEL_NAME = "yolov8n.pt"
CONF_THRESHOLD = 0.40  # Filter out low-confidence/flickering false detections
WINDOW_NAME = "Sensory-Pin: Assistive Navigation HUD"
MIN_FRAME = 800
MAX_FRAME = 45000

def auto_detect_port():
    """Auto-detects active ESP32 / USB Serial COM port."""
    ports = list(serial.tools.list_ports.comports())
    for p in ports:
        desc = p.description.lower()
        if "usb" in desc or "serial" in desc or "ch340" in desc or "cp210" in desc or "jtag" in desc:
            return p.device
    if ports:
        return ports[0].device
    return "COM9"

PORT = auto_detect_port()

print(f"Loading YOLO model ({MODEL_NAME})...")
model = YOLO(MODEL_NAME)
# Warm up PyTorch inference engine
model.predict(np.zeros((240, 320, 3), dtype=np.uint8), imgsz=IMG_SIZE, verbose=False)

print(f"Connecting to ESP32 on {PORT} @ {BAUD} baud...")
ser = serial.Serial()
ser.port = PORT
ser.baudrate = BAUD
ser.timeout = 0.5
ser.dtr = True   # REQUIRED for ESP32-S3 Native USB (OTG) to stream
ser.rts = False

try:
    ser.open()
except Exception as e:
    print(f"Could not open {PORT}: {e}")
    print("Please make sure the board is plugged in and no other Serial Monitor is running.")
    exit(1)

try:
    ser.set_buffer_size(rx_size=1 << 20, tx_size=4096)
except AttributeError:
    pass

ser.reset_input_buffer()
print(f"Connected to {PORT}! Streaming @ {BAUD} baud.")
print("Controls: 'q' to quit, 'f' to toggle fullscreen.\n")

cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL)
cv2.resizeWindow(WINDOW_NAME, 640, 480)

def show_status(msg, submsg=""):
    canvas = np.zeros((240, 320, 3), dtype=np.uint8)
    cv2.putText(canvas, msg, (15, 110), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 165, 255), 2)
    if submsg:
        cv2.putText(canvas, submsg, (15, 145), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 200, 200), 1)
    display = cv2.resize(canvas, (640, 480))
    cv2.imshow(WINDOW_NAME, display)
    cv2.waitKey(1)

def read_exact(ser_obj, n):
    data = bytearray()
    while len(data) < n:
        chunk = ser_obj.read(n - len(data))
        if not chunk:
            break
        data.extend(chunk)
    return bytes(data)

show_status("Connecting to Sensory-Pin...", f"Port: {PORT} @ {BAUD}")

hdr = bytearray()
dist_mm = 0
header_mode = None  # 4 = camera-only, 6 = dual-core with LiDAR distance

fps = 0.0
frame_count = 0
start_time = time.time()
fullscreen = False

try:
    while True:
        # Prevent queue latency
        if ser.in_waiting > 12000:
            ser.reset_input_buffer()
            hdr.clear()

        # Read 4-byte length
        while len(hdr) < 4:
            b = ser.read(4 - len(hdr))
            if not b:
                break
            hdr.extend(b)

        if len(hdr) < 4:
            show_status("Waiting for stream...", "Tap RST on ESP32 if not streaming")
            key = cv2.waitKey(1) & 0xFF
            if key == ord("q"):
                break
            continue

        frame_len = int.from_bytes(hdr[0:4], "little")
        if frame_len < MIN_FRAME or frame_len > MAX_FRAME:
            hdr.pop(0)
            continue
        hdr.clear()

        # Handle header protocol (4-byte or 6-byte)
        if header_mode is None:
            peek = read_exact(ser, 2)
            if len(peek) < 2:
                continue
            if peek[0] == 0xFF and peek[1] == 0xD8:
                header_mode = 4
                rest = read_exact(ser, frame_len - 2)
                jpg_data = peek + rest
                dist_mm = 0
            else:
                header_mode = 6
                dist_mm = int.from_bytes(peek, "little")
                jpg_data = read_exact(ser, frame_len)
        elif header_mode == 6:
            d_bytes = read_exact(ser, 2)
            dist_mm = int.from_bytes(d_bytes, "little") if len(d_bytes) == 2 else 0
            jpg_data = read_exact(ser, frame_len)
        else:
            dist_mm = 0
            jpg_data = read_exact(ser, frame_len)

        if len(jpg_data) < frame_len or jpg_data[:2] != b"\xff\xd8":
            continue

        nparr = np.frombuffer(jpg_data, np.uint8)
        frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        if frame is None:
            continue

        # Run YOLOv8 Nano with confidence threshold to remove jitter
        results = model.predict(source=frame, imgsz=IMG_SIZE, conf=CONF_THRESHOLD, verbose=False)
        boxes = results[0].boxes

        # FPS calculation
        frame_count += 1
        elapsed = time.time() - start_time
        if elapsed >= 0.5:
            fps = frame_count / elapsed
            frame_count = 0
            start_time = time.time()

        # Find primary foreground obstacle (largest box)
        primary_name = "None"
        primary_dir = "AHEAD"
        primary_box = None

        if len(boxes) > 0:
            largest = max(boxes, key=lambda b: (b.xyxy[0][2] - b.xyxy[0][0]) * (b.xyxy[0][3] - b.xyxy[0][1]))
            primary_box = largest
            cls_id = int(largest.cls[0])
            primary_name = model.names.get(cls_id, "Obstacle").upper()

            # Direction based on bounding box horizontal center (0 to 320)
            center_x = float(largest.xyxy[0][0] + largest.xyxy[0][2]) / 2.0
            if center_x < 110:
                primary_dir = "LEFT"
            elif center_x > 210:
                primary_dir = "RIGHT"
            else:
                primary_dir = "CENTER"

        # Determine Proximity Alert Level
        # Green = Safe (>100cm), Yellow = Caution (50-100cm), Red = Close/Danger (<50cm)
        if 0 < dist_mm < 30:
            status_text = "CRITICAL: TOO CLOSE (<3cm)!"
            alert_color = (0, 0, 255)      # Red
            dist_display = "< 3.0 cm (Near Limit)"
        elif 30 <= dist_mm < 500:
            status_text = "DANGER: CLOSE OBSTACLE!"
            alert_color = (0, 0, 255)      # Red
            dist_display = f"{dist_mm/10:.1f} cm ({dist_mm} mm)"
        elif dist_mm >= 500 and dist_mm < 1000:
            status_text = "CAUTION: OBSTACLE AHEAD"
            alert_color = (0, 215, 255)    # Amber/Yellow
            dist_display = f"{dist_mm/10:.1f} cm ({dist_mm} mm)"
        elif dist_mm >= 1000 and dist_mm <= 3500:
            status_text = "PATH CLEAR (SAFE)"
            alert_color = (0, 255, 0)      # Green
            dist_display = f"{dist_mm/10:.1f} cm ({dist_mm} mm)"
        else:
            status_text = "CLEAR (> 3.5 m)"
            alert_color = (255, 200, 0)    # Cyan/Light Blue
            dist_display = "No Obstacle in Range"

        # Draw Clean Bounding Boxes with attached distance
        annotated = frame.copy()
        for b in boxes:
            x1, y1, x2, y2 = map(int, b.xyxy[0])
            cls_name = model.names.get(int(b.cls[0]), "Obj")
            is_primary = (b is primary_box)
            box_col = alert_color if is_primary else (200, 200, 200)
            thickness = 2 if is_primary else 1

            cv2.rectangle(annotated, (x1, y1), (x2, y2), box_col, thickness)

            # Clean label without decimal fractions
            if is_primary and dist_mm > 0:
                tag = f"{cls_name.upper()} | {dist_mm/10:.0f}cm"
            else:
                tag = f"{cls_name.upper()}"

            # Tag background
            (tw, th), _ = cv2.getTextSize(tag, cv2.FONT_HERSHEY_SIMPLEX, 0.45, 1)
            cv2.rectangle(annotated, (x1, max(0, y1 - 18)), (x1 + tw + 6, max(18, y1)), box_col, -1)
            cv2.putText(annotated, tag, (x1 + 3, max(14, y1 - 4)),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.45, (0, 0, 0), 1)

        # Upscale frame to 640x480 for clear high-resolution display
        hud = cv2.resize(annotated, (640, 480), interpolation=cv2.INTER_LINEAR)

        # Draw Top HUD Navigation Banner (Black translucent background)
        cv2.rectangle(hud, (0, 0), (640, 70), (20, 20, 20), -1)
        cv2.line(hud, (0, 70), (640, 70), alert_color, 2)

        # Top line: Target Object & Direction
        obj_text = f"TARGET: {primary_name}  [{primary_dir}]"
        cv2.putText(hud, obj_text, (15, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2)

        # Top line right: FPS
        cv2.putText(hud, f"FPS: {fps:.1f}", (530, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (150, 150, 150), 1)

        # Second line: Large Distance & Status
        dist_str = f"DISTANCE: {dist_display}"
        cv2.putText(hud, dist_str, (15, 58), cv2.FONT_HERSHEY_SIMPLEX, 0.75, alert_color, 2)
        cv2.putText(hud, f"[{status_text}]", (350, 58), cv2.FONT_HERSHEY_SIMPLEX, 0.55, alert_color, 2)

        # Bottom Sub-Bar: Hardware info
        cv2.rectangle(hud, (0, 455), (640, 480), (10, 10, 10), -1)
        cv2.putText(hud, "Sensory-Pin Assistive Wearable | ToF LiDAR 8x8 + OV2640 Cam | 921600 Baud",
                    (15, 472), cv2.FONT_HERSHEY_SIMPLEX, 0.42, (120, 120, 120), 1)

        cv2.imshow(WINDOW_NAME, hud)

        key = cv2.waitKey(1) & 0xFF
        if key == ord("q"):
            break
        elif key == ord("f"):
            fullscreen = not fullscreen
            cv2.setWindowProperty(WINDOW_NAME, cv2.WND_PROP_FULLSCREEN,
                                 cv2.WINDOW_FULLSCREEN if fullscreen else cv2.WINDOW_NORMAL)

except KeyboardInterrupt:
    pass
finally:
    try:
        ser.close()
    except Exception:
        pass
    cv2.destroyAllWindows()
    print("Stream closed.")
