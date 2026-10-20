import time
import cv2
import numpy as np
import serial
from ultralytics import YOLO

# ---- Settings ----
PORT = "COM7"        # change to your port (Device Manager -> Ports)
BAUD = 921600        # must match SERIAL_BAUD in the .ino
DTR = False          # set True if you use the native USB (OTG) port and get no data
IMG_SIZE = 416       # YOLO inference size
MODEL = "yolo26n.pt"
MIN_FRAME = 1000
MAX_FRAME = 100000
WINDOW = "ESP32-S3 YOLO26n"

print("Loading model...")
model = YOLO(MODEL)

cv2.namedWindow(WINDOW, cv2.WINDOW_NORMAL)


def status(msg, sub=""):
    canvas = np.zeros((240, 320, 3), dtype=np.uint8)
    cv2.putText(canvas, msg, (15, 110), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 165, 255), 2)
    if sub:
        cv2.putText(canvas, sub, (15, 145), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 200, 200), 1)
    cv2.imshow(WINDOW, canvas)


def open_port():
    ser = serial.Serial()
    ser.port = PORT
    ser.baudrate = BAUD
    ser.timeout = 0.5
    ser.dtr = DTR
    ser.rts = False
    ser.open()
    try:
        ser.set_buffer_size(rx_size=1 << 20, tx_size=4096)
    except Exception:
        pass
    ser.reset_input_buffer()
    return ser


def read_exact(ser, n):
    data = bytearray()
    while len(data) < n:
        chunk = ser.read(n - len(data))
        if not chunk:
            break
        data.extend(chunk)
    return bytes(data)


def stream(ser):
    """Yield JPEG bytes per frame, or None if nothing arrives. Raises on port errors."""
    hdr = bytearray()
    while True:
        while len(hdr) < 4:
            b = ser.read(4 - len(hdr))
            if not b:
                break
            hdr.extend(b)
        if len(hdr) < 4:
            yield None
            continue

        n = int.from_bytes(hdr, "little")
        if n < MIN_FRAME or n > MAX_FRAME:
            hdr.pop(0)          # resync one byte at a time
            continue
        hdr.clear()

        jpg = read_exact(ser, n)
        if len(jpg) < n:
            continue
        if jpg[:2] != b"\xff\xd8":
            continue
        yield jpg


fps, count, t0 = 0.0, 0, time.time()
fullscreen = False
quit_now = False

while not quit_now:
    # ---- (re)connect ----
    ser = None
    try:
        status("Connecting...", f"{PORT} @ {BAUD}")
        cv2.waitKey(1)
        ser = open_port()
        print("Connected! Press 'q' to quit, 'f' for fullscreen.")
    except (serial.SerialException, OSError) as e:
        status(f"Cannot open {PORT}", "Close Serial Monitor / replug board")
        print(f"Open failed: {e}")
        for _ in range(20):                 # wait ~2 s, stay responsive to 'q'
            if (cv2.waitKey(100) & 0xFF) == ord("q"):
                quit_now = True
                break
        continue

    # ---- main loop ----
    try:
        for jpg in stream(ser):
            if jpg is None:
                status("0 bytes coming from ESP32!", "Check port / USB CDC / press RST")
            else:
                frame = cv2.imdecode(np.frombuffer(jpg, np.uint8), cv2.IMREAD_COLOR)
                if frame is not None:
                    try:
                        result = model.predict(source=frame, imgsz=IMG_SIZE, verbose=False)[0]
                        shown = result.plot()
                    except Exception as e:
                        print(f"Inference error: {e}")
                        shown = frame

                    count += 1
                    if time.time() - t0 >= 0.5:
                        fps = count / (time.time() - t0)
                        count, t0 = 0, time.time()
                    cv2.putText(shown, f"FPS: {fps:.1f}", (10, 25),
                                cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 0), 2)
                    cv2.imshow(WINDOW, shown)

            key = cv2.waitKey(1) & 0xFF
            if key == ord("q"):
                quit_now = True
                break
            if key == ord("f"):
                fullscreen = not fullscreen
                cv2.setWindowProperty(
                    WINDOW, cv2.WND_PROP_FULLSCREEN,
                    cv2.WINDOW_FULLSCREEN if fullscreen else cv2.WINDOW_NORMAL)
    except KeyboardInterrupt:
        quit_now = True
    except (serial.SerialException, OSError) as e:
        print(f"Serial lost ({e}). Reconnecting...")
        status("Connection lost", "Reconnecting...")
        cv2.waitKey(1)
        time.sleep(1.0)
    finally:
        try:
            if ser is not None:
                ser.close()
        except Exception:
            pass

cv2.destroyAllWindows()