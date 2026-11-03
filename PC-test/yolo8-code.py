"""
=============================================================================
SENSORY-PIN: REAL-TIME YOLOv8 NANO DETECTION & DISTANCE HUD
=============================================================================
Architecture:
  - Connects to ESP32-S3 over USB Serial at 921600 baud.
  - Auto-detects whether the board is running:
      A. Single-Core Camera Stream (4-byte header: length only)
      B. Dual-Core Camera + LiDAR (6-byte header: length + obstacle distance)
  - Runs lightweight YOLOv8 Nano (yolov8n.pt) at 320x240 (~16ms on CPU).
  - Displays bounding boxes, confidence, class names, and FPS.
  - In Dual Mode: Overlays live color-coded LiDAR obstacle distance (mm / cm)
    in the top HUD and directly below the primary detected object box.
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
BAUD = 921600        # High-speed 921600 baud for 30+ FPS real-time streaming
IMG_SIZE = 320       # 320x240 QVGA matches YOLO 320 for ultra-fast CPU inference (~16ms)
MODEL_NAME = "yolov8n.pt"  # Lightweight nano model
WINDOW_NAME = "Sensory-Pin: ESP32-S3 YOLOv8 Real-Time Stream"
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
# Warm up PyTorch engine so full 30 FPS begins immediately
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
    print("Please make sure the board is plugged in and no Serial Monitor is running.")
    exit(1)

try:
    ser.set_buffer_size(rx_size=1 << 20, tx_size=4096)
except AttributeError:
    pass

ser.reset_input_buffer()
print(f"Connected to {PORT}! Streaming @ {BAUD} baud.")
print("Controls: 'q' to quit, 'f' to toggle fullscreen.\n")

cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL)

def show_status(msg, submsg=""):
    canvas = np.zeros((240, 320, 3), dtype=np.uint8)
    cv2.putText(canvas, msg, (15, 110), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 165, 255), 2)
    if submsg:
        cv2.putText(canvas, submsg, (15, 145), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 200, 200), 1)
    cv2.imshow(WINDOW_NAME, canvas)
    cv2.waitKey(1)

def read_exact(ser_obj, n):
    data = bytearray()
    while len(data) < n:
        chunk = ser_obj.read(n - len(data))
        if not chunk:
            break
        data.extend(chunk)
    return bytes(data)

show_status("Waiting for stream...", f"Port: {PORT} @ {BAUD}")

hdr = bytearray()
dist_mm = None
header_mode = None  # Auto-detected on frame 1: 4 (Camera only) or 6 (Dual with ToF)

fps = 0.0
frame_count = 0
start_time = time.time()
fullscreen = False

try:
    while True:
        # If RX buffer backed up during heavy inference, flush stale backlog for real-time 0 latency
        if ser.in_waiting > 12000:
            ser.reset_input_buffer()
            hdr.clear()

        # Read 4-byte length header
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
            hdr.pop(0)  # Resync by 1 byte
            continue
        hdr.clear()

        # Auto-detect mode on first frame, then use zero-overhead direct reads
        if header_mode is None:
            peek = read_exact(ser, 2)
            if len(peek) < 2:
                continue
            if peek[0] == 0xFF and peek[1] == 0xD8:
                header_mode = 4
                rest = read_exact(ser, frame_len - 2)
                jpg_data = peek + rest
                dist_mm = None
            else:
                header_mode = 6
                dist_mm = int.from_bytes(peek, "little")
                jpg_data = read_exact(ser, frame_len)
        elif header_mode == 6:
            d_bytes = read_exact(ser, 2)
            dist_mm = int.from_bytes(d_bytes, "little") if len(d_bytes) == 2 else None
            jpg_data = read_exact(ser, frame_len)
        else:
            dist_mm = None
            jpg_data = read_exact(ser, frame_len)

        if len(jpg_data) < frame_len or jpg_data[:2] != b"\xff\xd8":
            continue

        nparr = np.frombuffer(jpg_data, np.uint8)
        frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        if frame is None:
            continue

        # Real-time YOLOv8 Nano inference
        results = model.predict(source=frame, imgsz=IMG_SIZE, verbose=False)
        annotated = results[0].plot()

        frame_count += 1
        elapsed = time.time() - start_time
        if elapsed >= 0.5:
            fps = frame_count / elapsed
            frame_count = 0
            start_time = time.time()

        cv2.putText(annotated, f"FPS: {fps:.1f}", (10, 25),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 0), 2)

        if dist_mm is not None and dist_mm > 0:
            # Color code: Red (<50cm), Yellow (50cm-100cm), Green (>100cm)
            color = (0, 0, 255) if dist_mm < 500 else ((0, 255, 255) if dist_mm < 1000 else (0, 255, 0))
            dist_text = f"LiDAR: {dist_mm} mm ({dist_mm/10:.1f} cm)"
            cv2.putText(annotated, dist_text, (10, 52),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.65, color, 2)

            # Also tag the largest foreground detected object box
            boxes = results[0].boxes
            if len(boxes) > 0:
                largest_box = max(boxes, key=lambda b: (b.xyxy[0][2] - b.xyxy[0][0]) * (b.xyxy[0][3] - b.xyxy[0][1]))
                x1, y1, x2, y2 = map(int, largest_box.xyxy[0])
                lbl_pos = (max(x1, 10), min(y2 + 18, 235))
                cv2.putText(annotated, f"Dist: {dist_mm/10:.1f}cm", lbl_pos,
                            cv2.FONT_HERSHEY_SIMPLEX, 0.55, color, 2)

        cv2.imshow(WINDOW_NAME, annotated)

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
