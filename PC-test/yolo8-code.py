import time
import cv2
import numpy as np
import serial
import serial.tools.list_ports
from ultralytics import YOLO

# ---- Configuration ----
BAUD = 460800
IMG_SIZE = 320
MODEL_NAME = "yolov8n.pt"  # Lightweight nano model
WINDOW_NAME = "Sensory-Pin: ESP32-S3 YOLOv8 Object Detection"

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
print(f"Connected to {PORT}! Press 'q' to quit, 'f' to toggle fullscreen.\n")

cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_NORMAL)

def show_status(msg, submsg=""):
    canvas = np.zeros((240, 320, 3), dtype=np.uint8)
    cv2.putText(canvas, msg, (15, 110), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 165, 255), 2)
    if submsg:
        cv2.putText(canvas, submsg, (15, 145), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 200, 200), 1)
    cv2.imshow(WINDOW_NAME, canvas)
    cv2.waitKey(1)

show_status("Waiting for ESP32 camera stream...", f"Port: {PORT} @ {BAUD}")

def read_exact(ser_obj, n):
    data = bytearray()
    while len(data) < n:
        chunk = ser_obj.read(n - len(data))
        if not chunk:
            break
        data.extend(chunk)
    return bytes(data)

fps = 0.0
frame_count = 0
start_time = time.time()
fullscreen = False
sliding_hdr = bytearray()

try:
    while True:
        # Read at least 6 bytes to inspect header format
        while len(sliding_hdr) < 6:
            b = ser.read(6 - len(sliding_hdr))
            if not b:
                break
            sliding_hdr.extend(b)

        if len(sliding_hdr) < 6:
            show_status("Waiting for stream...", "Tap RST on ESP32 if not streaming")
            key = cv2.waitKey(1) & 0xFF
            if key == ord("q"):
                break
            continue

        frame_len = int.from_bytes(sliding_hdr[0:4], "little")

        # Sanity check frame size (QVGA is typically 2,000 to 35,000 bytes)
        if frame_len < 800 or frame_len > 45000:
            sliding_hdr.pop(0)
            cv2.waitKey(1)
            continue

        # Check if 4-byte header (Camera-only): bytes 4 & 5 are 0xFF, 0xD8
        if sliding_hdr[4] == 0xFF and sliding_hdr[5] == 0xD8:
            dist_mm = None
            soi_bytes = bytes(sliding_hdr[4:6])
            sliding_hdr.clear()
            rest = read_exact(ser, frame_len - 2)
            if len(rest) < (frame_len - 2):
                continue
            jpg_data = soi_bytes + rest
        else:
            # Check if 6-byte header (Dual Camera + ToF distance):
            # Read next 2 bytes to check for JPEG SOI (0xFF, 0xD8)
            extra = ser.read(2)
            if len(extra) == 2 and extra[0] == 0xFF and extra[1] == 0xD8:
                dist_mm = int.from_bytes(sliding_hdr[4:6], "little")
                soi_bytes = extra
                sliding_hdr.clear()
                rest = read_exact(ser, frame_len - 2)
                if len(rest) < (frame_len - 2):
                    continue
                jpg_data = soi_bytes + rest
            else:
                sliding_hdr.pop(0)
                continue

        nparr = np.frombuffer(jpg_data, np.uint8)
        frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

        if frame is not None:
            results = model.predict(source=frame, imgsz=IMG_SIZE, verbose=False)
            annotated = results[0].plot()

            frame_count += 1
            elapsed = time.time() - start_time
            if elapsed >= 0.25:
                fps = frame_count / elapsed
                frame_count = 0
                start_time = time.time()

            cv2.putText(annotated, f"FPS: {fps:.1f}", (10, 25),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 0), 2)

            if dist_mm is not None:
                cv2.putText(annotated, f"Dist: {dist_mm} mm", (10, 50),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)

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
