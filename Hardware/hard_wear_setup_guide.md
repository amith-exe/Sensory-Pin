# ESP32-S3 Camera + YOLO Hardware Setup Guide

Stream camera frames from a **Freenove ESP32-S3 WROOM** board to your PC over USB, and run object detection on them with **YOLOv8n** (Version A) or **YOLO26n** (Version B).

Both versions use the **same firmware**. Only the PC listener script differs.

---

## 1. What you need

- Freenove ESP32-S3 WROOM board with the camera (OV2640) attached
- USB-C cable (a data cable, not charge-only)
- Windows PC with Python 3.9 or newer
- Arduino IDE 2.x

---

## 2. Arduino IDE setup (one time)

1. Install **Arduino IDE 2.x** from arduino.cc.
2. Open **File → Preferences** and add this to *Additional boards manager URLs*:
   ```
   https://espressif.github.io/arduino-esp32/package_esp32_index.json
   ```
3. Open **Tools → Board → Boards Manager**, search for **esp32** (by Espressif Systems) and click Install.
4. Create a new sketch, save it as **`esp32_camera_stream`**, and paste the firmware from section 5 into it.
   The sketch folder name must match the `.ino` file name.

### Tools menu settings

| Setting | Value |
|---|---|
| Board | **ESP32S3 Dev Module** |
| PSRAM | **OPI PSRAM** (required, the camera frame buffers live here) |
| Flash Size | 8MB (64Mb) |
| Partition Scheme | 8M with spiffs (3MB APP / 1.5MB SPIFFS) |
| Upload Speed | 921600 |
| USB CDC On Boot | see the table below |
| Port | the COM port of your board |

If the upload fails with the partition or flash settings above, set them back to the defaults and try again.

---

## 3. Which USB port to use

The Freenove board has **two USB-C ports**. The setting **USB CDC On Boot** must match the port you plug into.

| Port you plug into | USB CDC On Boot | Notes |
|---|---|---|
| **UART port** (CH340 chip) | **Disabled** | Most reliable for streaming. Use `DTR = False` in the Python script. |
| **USB / OTG port** (native USB) | **Enabled** | Baud rate is ignored. If you get "0 bytes", set `DTR = True` in the Python script. |

After changing USB CDC On Boot, **re-upload the sketch** and unplug and replug the board.

---

## 4. Upload the firmware

1. Plug the board into the port you chose in section 3.
2. Select the correct **Port** under Tools.
3. Click **Upload**.
4. If the board is not detected or the upload hangs: hold the **BOOT** button, tap **RST**, release **BOOT**, then upload again. Press **RST** once after the upload finishes.
5. **Close the Serial Monitor**. Only one program can use the COM port at a time.

### LED guide (GPIO2)

| LED behavior | Meaning |
|---|---|
| 5 quick blinks at power-up | Board booted |
| Toggles quickly all the time | Streaming frames (normal) |
| Fast, even blinking forever | Camera init failed (check PSRAM setting and the camera ribbon cable) |
| Slow blinking (about 0.4 s) | Frame capture is failing |

---

## 5. Firmware (paste into `esp32_camera_stream.ino`)

```cpp
/*
  ESP32-S3 camera -> Serial streamer (camera only)
  Protocol: [4-byte little-endian length][raw JPEG bytes], repeated forever.

  Arduino IDE settings:
    Board: ESP32S3 Dev Module
    PSRAM: OPI PSRAM
    USB CDC On Boot: Disabled -> plug into the UART (CH340) USB port
                     Enabled  -> plug into the native USB (OTG) port

  No Serial.print anywhere: stray text would corrupt the binary stream.
  LED on GPIO2: 5 blinks at boot, fast endless blink = camera init failed,
  slow blink = frame capture failing, toggles once per frame = streaming.
*/

#include "esp_camera.h"

// ---- Freenove ESP32-S3 WROOM camera pins ----
#define PWDN_GPIO_NUM     -1
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM     15
#define SIOD_GPIO_NUM      4
#define SIOC_GPIO_NUM      5
#define Y2_GPIO_NUM       11
#define Y3_GPIO_NUM        9
#define Y4_GPIO_NUM        8
#define Y5_GPIO_NUM       10
#define Y6_GPIO_NUM       12
#define Y7_GPIO_NUM       18
#define Y8_GPIO_NUM       17
#define Y9_GPIO_NUM       16
#define VSYNC_GPIO_NUM     6
#define HREF_GPIO_NUM      7
#define PCLK_GPIO_NUM     13

#define STATUS_LED_PIN     2
#define SERIAL_BAUD   921600   // must match BAUD in the Python listener

bool initCamera() {
  camera_config_t config = {};
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;

  config.pin_d0 = Y2_GPIO_NUM; config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM; config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM; config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM; config.pin_d7 = Y9_GPIO_NUM;

  config.pin_xclk  = XCLK_GPIO_NUM;
  config.pin_pclk  = PCLK_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM;
  config.pin_href  = HREF_GPIO_NUM;

  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;

  config.pin_pwdn  = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;

  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_HVGA;  // 480x320: sharper than QVGA, still fast over serial
  config.jpeg_quality = 10;              // lower number = better quality
  config.fb_location  = CAMERA_FB_IN_PSRAM;
  config.grab_mode    = CAMERA_GRAB_LATEST;
  config.fb_count     = psramFound() ? 2 : 1;

  if (esp_camera_init(&config) != ESP_OK) {
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  s->set_whitebal(s, 1);
  s->set_exposure_ctrl(s, 1);
  s->set_aec2(s, 1);
  s->set_gain_ctrl(s, 1);
  s->set_lenc(s, 1);
  s->set_bpc(s, 1);
  s->set_wpc(s, 1);
  return true;
}

void blinkError() {
  while (true) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(150);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(150);
  }
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);

  for (int i = 0; i < 5; i++) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(100);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(100);
  }

  Serial.begin(SERIAL_BAUD);
  delay(200);

  if (!initCamera()) {
    blinkError();
  }
}

void loop() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(400);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(400);
    return;
  }

  uint32_t len = fb->len;
  Serial.write((uint8_t*)&len, 4);
  Serial.write(fb->buf, fb->len);
  esp_camera_fb_return(fb);

  static bool led = false;
  led = !led;
  digitalWrite(STATUS_LED_PIN, led);
}
```

---

## 6. PC setup (one time)

1. Install **Python 3.9+** from python.org (tick *Add Python to PATH*).
2. Open a terminal (PowerShell) and run:
   ```
   pip install -U ultralytics opencv-python pyserial numpy
   ```
   `-U` matters for Version B, because YOLO26 needs a recent Ultralytics.
3. Find your COM port: **Device Manager → Ports (COM & LPT)**. Look for *USB-SERIAL CH340 (COMx)* on the UART port, or *USB Serial Device (COMx)* on the OTG port.
4. Put `PORT = "COMx"` in the script you run.

The model file (`yolov8n.pt` or `yolo26n.pt`) downloads automatically the first time you run the script, so the PC needs internet once.

---

## 7. Version A: YOLOv8n listener

Save as **`esp32_listener.py`**.

```python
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
MODEL = "yolov8n.pt"
MIN_FRAME = 1000
MAX_FRAME = 100000
WINDOW = "ESP32-S3 YOLO"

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
```

---

## 8. Version B: YOLO26n listener

Save as **`esp32_listener_yolo26n.py`**. It is identical to Version A except for the model name and the window title.

```python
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
```

---

## 9. Run it

1. Flash the firmware (section 4) and leave the board plugged in.
2. Close the Arduino Serial Monitor.
3. In PowerShell, go to the folder with the script and run one of:
   ```
   python esp32_listener.py
   python esp32_listener_yolo26n.py
   ```
4. Keys in the window: **q** quit, **f** fullscreen.

---

## 10. Troubleshooting

| Problem | Fix |
|---|---|
| "0 bytes coming from ESP32!" | Wrong COM port, or USB CDC On Boot does not match the port you plugged into (section 3). Press **RST** on the board. On the OTG port, set `DTR = True`. |
| "Cannot open COMx" or permission error | Close the Arduino Serial Monitor and any other running copy of the script. Unplug and replug the board. |
| COM port changes after replugging | Check Device Manager again and update `PORT`. |
| LED blinks fast and evenly forever | Camera init failed. Set **PSRAM → OPI PSRAM**, re-upload, and reseat the camera ribbon cable. |
| Garbled or torn picture | Make sure `BAUD` in Python matches `SERIAL_BAUD` in the sketch. |
| Blurry image | Gently twist the camera lens to focus, and add more light. |
| Slow FPS | Lower `IMG_SIZE` to 320 in the Python script, or change the sketch to `FRAMESIZE_QVGA`. |
| `yolo26n.pt` fails to load | Run `pip install -U ultralytics`. |
| It does not detect a "switch board" | `yolov8n.pt` and `yolo26n.pt` only know the 80 COCO classes, and a switch board is not one of them. Use YOLO-World or train a custom model to detect it. |

---

## 11. Quick reference

| Item | Value |
|---|---|
| Camera resolution | 480x320 (HVGA), JPEG quality 10 |
| Serial baud | 921600 (same in sketch and Python) |
| Frame format | 4-byte little-endian length, then JPEG bytes |
| Status LED | GPIO2 |
| Port | COM7 by default, change to match Device Manager |