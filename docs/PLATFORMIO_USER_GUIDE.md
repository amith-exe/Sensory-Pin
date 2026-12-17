# Complete PlatformIO User Guide: ESP32-S3 + VL53L5CX 3D Object Tracking

This guide documents the complete hardware setup, PlatformIO configuration, firmware details, and step-by-step instructions to compile, flash, and test the project on your own.

---

## 1. Hardware Overview & Wiring

### Devices Used
* **Microcontroller:** Freenove ESP32-S3 WROOM (N16R8 variant: 16MB Flash, 8MB Octal OPI PSRAM).
* **Sensor:** STMicroelectronics VL53L5CX Time-of-Flight (ToF) 8×8 multizone ranging sensor (64 zones, 45° Field of View).

### Wiring Table
| VL53L5CX Sensor Pin | ESP32-S3 GPIO | Description |
|---|---|---|
| **SDA** | **GPIO 21** | I2C Serial Data line |
| **SCL** | **GPIO 47** | I2C Serial Clock line (400 kHz Fast Mode) |
| **3V3 (VCC)** | **3V3** | 3.3V Power from ESP32 |
| **GND** | **GND** | Common Ground |
| *(Internal LED)* | **GPIO 2** | Onboard Blue Status LED (Active HIGH when object detected) |

> [!IMPORTANT]
> The Freenove board connects an OV2640 camera to pins `GPIO 4` through `GPIO 18`. Using `GPIO 21` (SDA) and `GPIO 47` (SCL) avoids all camera pin conflicts, allowing camera streaming and ToF sensing to operate simultaneously.

---

## 2. Project File Structure

```text
Sensory-Pin/
│
├── docs/
│   ├── PROJECT_DOCUMENTATION.md       <-- System & software architecture overview
│   ├── HARDWARE_ARCHITECTURE_GUIDE.md <-- Hardware RAM, DMA, I2C & wireless roadmap
│   ├── hardware_setup_guide.md        <-- Camera & YOLO reference guide
│   ├── PLATFORMIO_USER_GUIDE.md       <-- This manual
│   └── MODEL_DETECTION_CLASSES.md     <-- Supported COCO-80 object classes
│
├── Hardware/
│   ├── datasheets/                    <-- Sensor component datasheets
│   ├── pinouts/                       <-- Board pinout diagrams
│   │
│   └── Firmware/
│       ├── platformio.ini             <-- PlatformIO configuration file
│       │
│       ├── dual_camera_lidar/         <-- [PRODUCTION FIRMWARE]
│       │   └── dual_camera_lidar.ino  <-- Dual-Core Camera + ToF distance v2.1.0
│       │
│       └── tests/                     <-- [TEST & CALIBRATION FIRMWARE]
│           ├── lidar_test/
│           │   └── lidar_test.ino     <-- Standalone 8x8 LiDAR testing firmware
│           ├── camera_stream/
│           │   └── camera_stream.ino  <-- Pure Camera streamer for YOLO (32+ FPS)
│           └── v1_test_wired/
│               └── v1_test_wired.ino  <-- ToF-only 3D tracking & ASCII radar
│
└── PC-test/                           <-- PC-side Python visualizers & detectors
    ├── yolo8-code.py                  <-- Real-time YOLOv8 object detection + HUD
    ├── lidar_visualizer.py            <-- 8x8 LiDAR interactive depth visualizer
    ├── test_lidar_cli.py              <-- CLI 8x8 matrix tester
    └── test_sensor.py                 <-- Standalone Python live test monitor
```

---

## 3. The `platformio.ini` Configuration Explained

The `platformio.ini` file located at `Hardware/Firmware/platformio.ini` contains the build rules:

```ini
[platformio]
; Choose which sketch to build:
; [PRODUCTION FIRMWARE]
src_dir = dual_camera_lidar            ; Dual-Core: Camera + VL53L5CX LiDAR v2.1.0

; [TEST & CALIBRATION FIRMWARE]
; src_dir = tests/lidar_test           ; Standalone 8x8 LiDAR Visualizer
; src_dir = tests/camera_stream        ; Pure OV2640 Camera Streamer
; src_dir = tests/v1_test_wired        ; Standalone ToF Radar & Telemetry
```

[env:freenove_n16r8]
platform = espressif32
board = freenove_esp32_s3_wroom
framework = arduino

; N16R8 Hardware Parameters: 16MB Flash + 8MB Octal (OPI) PSRAM
board_upload.flash_size = 16MB
board_upload.maximum_size = 16777216

board_build.flash_mode = qio
board_build.arduino.memory_type = qio_opi
board_build.partitions = default_16MB.csv

; CRITICAL: Remove default disabled USB CDC from the Freenove board definition
build_unflags = 
    -DARDUINO_USB_CDC_ON_BOOT=0

; CRITICAL: Enable PSRAM and Native USB-Serial/JTAG CDC
build_flags = 
    -D BOARD_HAS_PSRAM
    -D ARDUINO_USB_MODE=0
    -D ARDUINO_USB_CDC_ON_BOOT=1

monitor_speed = 921600
upload_speed = 921600

lib_deps =
    sparkfun/SparkFun VL53L5CX Arduino Library @ ^1.0.3
```

### Why these settings are critical:
1. **`src_dir = dual_camera_lidar`:** Tells PlatformIO which firmware sketch folder to compile (defaults to the dual-core production firmware). To compile a test sketch, set `src_dir = tests/lidar_test`. Without this directive, PlatformIO searches only for `src/` and reports `Nothing to build`.
2. **`qio_opi` & `-D BOARD_HAS_PSRAM`:** Enables the 8MB Octal PSRAM. Without `-D BOARD_HAS_PSRAM`, the Arduino runtime will not allocate PSRAM into the heap.
3. **`build_unflags` & `ARDUINO_USB_MODE=0` / `ARDUINO_USB_CDC_ON_BOOT=1`:**
   * The default board profile disables USB CDC on boot (`-DARDUINO_USB_CDC_ON_BOOT=0`).
   * By unflagging that and setting `ARDUINO_USB_MODE=0` with `ARDUINO_USB_CDC_ON_BOOT=1`, the ESP32-S3's hardware USB-Serial/JTAG controller routes all `Serial.print()` statements directly through your USB cable without needing an external CH340 chip.

---

## 4. How to Build & Flash by Yourself (Step-by-Step)

### Method A: Using the VS Code Graphical Interface (GUI)

1. **Open the Firmware Folder:**
   * Open VS Code / Antigravity IDE.
   * Go to **File → Open Folder...** and select:
     `Hardware/Firmware`
2. **Plug in your ESP32-S3:**
   * Use a reliable USB-C **data** cable.
   * Plug into the port labeled **USB** (or UART).
3. **Build the Code (Verify):**
   * In the bottom blue toolbar, click the **Checkmark icon `[✓]`** (`PlatformIO: Build`).
   * Verify it says `[SUCCESS]`.
4. **Upload to the Board:**
   * In the bottom blue toolbar, click the **Right Arrow icon `[→]`** (`PlatformIO: Upload`).
   * PlatformIO will automatically detect your COM port (e.g. `COM7`), erase flash, and write the binary.
5. **Open Serial Monitor:**
   * In the bottom blue toolbar, click the **Plug icon `[🔌]`** (`PlatformIO: Serial Monitor`).
   * Ensure the baud rate matches `platformio.ini` (`921600` or `115200`).

---

### Method B: Using Terminal / PowerShell

Open PowerShell in the `Hardware/Firmware` folder and run:

1. **Compile the code:**
   ```powershell
   pio run
   ```
   *(Or if using uv: `uvx platformio run`)*

2. **Upload to ESP32-S3:**
   ```powershell
   pio run --target upload
   ```
   *(Or if using uv: `uvx platformio run --target upload`)*

3. **Start Serial Monitor:**
   ```powershell
   pio device monitor -b 921600
   ```

---

### Method C: Using the Standalone Python Test Script

In the project root, run the test script:
```powershell
python "PC-test\test_sensor.py"
```
* Auto-detects the active ESP32 COM port (`COM9` or `COM7`).
* Streams live telemetry and ASCII radar directly into your PowerShell window.
* Exit anytime by pressing `Ctrl + C`.

---

## 5. Understanding the Telemetry & Output

When running, the sensor samples at **15 Hz** and outputs real-time tracking data:

```text
[TRACK] Dir: [Bottom-Center] | Distance (Z): 1674 mm (167.4 cm)
        Offset: X=95 mm (Right), Y=446 mm (Down) | Zones: 35

+-----------------------+
| 8x8 FOV Object Radar  |
+-----------------------+
|  .  .  .  .  .  .  .  .  |
|  .  .  .  .  .  .  .  .  |
|  .  .  .  .  .  .  .  .  |
|  .  .  .  .  .  .  .  .  |
|  .  .  .  .  .  .  .  .  |
|  .  .  .  .  *  .  *  *  |
|  .  .  .  *  #  *  *  *  |
|  *  *  *  *  *  *  *  *  |
+-----------------------+
Legend: [#] Center  [*] Object  [.] Clear
```

### Coordinate & Tracking Math:
* **Distance ($Z$):** Weighted mean distance (in mm) of the nearest detected object cluster.
* **Horizontal Offset ($X$):** Millimeter displacement from sensor optical axis (+: Right, -: Left).
  $$X = Z \times \tan\left(\frac{\text{Col}_{\text{centroid}} - 3.5}{3.5} \times 22.5^\circ\right)$$
* **Vertical Offset ($Y$):** Millimeter elevation (+: Up, -: Down).
  $$Y = Z \times \tan\left(\frac{3.5 - \text{Row}_{\text{centroid}}}{3.5} \times 22.5^\circ\right)$$
* **Radar Symbols:**
  * `[#]`: Calculated sub-zone center of mass (Centroid) of the target.
  * `[*]`: Foreground object surface zones.
  * `[.]`: Background or clear space.

---

## 6. Troubleshooting & Gotchas

### 1. The COM Port Number Changed After Uploading
* **Why it happens:** During flashing, the ESP32-S3 is in ROM bootloader mode (e.g. `COM7`). When the firmware boots with Native USB CDC enabled, Windows re-enumerates the USB interface as an Arduino Serial Device (e.g. `COM9`).
* **Fix:** When connecting to the Serial Monitor, pick the newly enumerated port (`COM9`).

### 2. "PermissionError: Access is denied" on COM Port
* **Why it happens:** Windows allows only one application to open a COM port at a time. If the VS Code Serial Monitor is running, Python or PlatformIO Upload cannot access the port.
* **Fix:** Close the Serial Monitor tab (trash can icon in terminal) before running `pio run --target upload` or `test_sensor.py`.

### 3. Chip Stays in "waiting for download"
* **Why it happens:** After esptool resets via RTS/DTR, the ESP32-S3's USB controller occasionally stays strapped in bootloader mode.
* **Fix:** Press the physical **`RST`** button once on the ESP32-S3 board.

### 4. `[ERROR] VL53L5CX sensor not detected!`
* **Why it happens:** I2C communication failed during `Wire.begin(21, 47)` or during the 86KB firmware upload to the sensor.
* **Fix:**
  1. Verify SDA is securely wired to pin `GPIO 21`.
  2. Verify SCL is securely wired to pin `GPIO 47`.
  3. Verify 3.3V and GND connections.
  4. Ensure sensor wires are relatively short (< 20 cm) for stable 400 kHz communication.

### 5. Garbled or Corrupted Characters in Terminal
* **Fix:** Verify your serial monitor baud rate is strictly set to **`115200`** (matching `Serial.begin(115200)` and `monitor_speed = 115200`).

