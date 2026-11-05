# ESP32-S3 Camera + LiDAR Hardware Setup Guide

Complete hardware setup, development environment configuration (**PlatformIO** & **Arduino IDE**), firmware flashing, and PC-side perception pipeline setup for the **Sensory-Pin** assistive navigation device.

The system streams synchronized OV2640 camera frames and STMicroelectronics VL53L5CX 8x8 multizone Time-of-Flight (ToF) depth telemetry from a **Freenove ESP32-S3 WROOM (N16R8)** over high-speed USB (921,600 baud) to run real-time obstacle detection and proximity warning on PC.

---

## 1. What You Need

### Hardware
* **Microcontroller:** Freenove ESP32-S3 WROOM (`N16R8` module: 16MB Flash, 8MB Octal OPI PSRAM).
* **Camera Module:** Onboard OV2640 2-Megapixel sensor with DVP ribbon cable.
* **LiDAR Sensor:** STMicroelectronics VL53L5CX 8×8 Multizone Time-of-Flight ranging sensor (45° FoV, up to 400 cm).
* **Cabling:** 4× DuPont jumper wires (Female-to-Female or soldered).
* **Data Cable:** USB-C to USB-A/C cable (must support high-speed data transmission, not a charge-only cable).

### Software & Toolchains
* **Windows PC:** Windows 10/11 with Python 3.9+ installed and added to `PATH`.
* **Firmware IDE (Choose one):**
  * **PlatformIO** (*Highly Recommended*): Automated dependency resolution, preconfigured 16MB Flash / 8MB OPI PSRAM flags, and one-click switching between firmware sketches.
  * **Arduino IDE 2.x**: Manual board manager, manual PSRAM/Partition selection, and manual library installation.

---

## 2. Hardware Wiring & Pinout

The VL53L5CX LiDAR communicates with the ESP32-S3 over standard I2C. Pins are chosen specifically to avoid conflicts with the onboard OV2640 camera (which uses GPIO 4 through 18).

| Sensor Pin | ESP32-S3 Pin | Function | Description |
|---|---|---|---|
| **VCC / 3V3** | **3V3** | Power | 3.3V power supply from the onboard LDO regulator |
| **GND** | **GND** | Ground | Common ground |
| **SDA** | **GPIO 21** | I2C Data | Serial Data line (400 kHz Fast Mode) |
| **SCL** | **GPIO 47** | I2C Clock | Serial Clock line (400 kHz Fast Mode) |
| *(Onboard LED)* | **GPIO 2** | Status | Blue onboard LED toggling on frame stream & proximity alert |

> [!IMPORTANT]
> Pin diagram reference: See [`Hardware/pinouts/freenove_esp32_s3_pinout.jpg`](file:///Hardware/pinouts/freenove_esp32_s3_pinout.jpg) for the physical board pinout.

---

## 3. PlatformIO Setup & Workflow (Recommended)

PlatformIO completely automates flash sizes, PSRAM allocation, build flags, and library dependencies via `Hardware/Firmware/platformio.ini`.

### Step 1: Install PlatformIO in VS Code / Antigravity IDE
1. Open **VS Code** (or Antigravity IDE).
2. Go to the **Extensions Marketplace** (`Ctrl + Shift + X`).
3. Search for **PlatformIO IDE** (by PlatformIO) and click **Install**.
4. Restart your editor once installation completes.

### Step 2: Open the Firmware Directory
Open the specific firmware directory in your editor:
* **File → Open Folder...** → Navigate to `Hardware/Firmware`.
* PlatformIO will automatically recognize `platformio.ini` and initialize the project environment.

### Step 3: Select Which Firmware to Flash
The project repository includes 4 firmware profiles configured in `Hardware/Firmware/platformio.ini`. Open `platformio.ini` and set `src_dir` to your desired firmware:

```ini
[platformio]
; [PRODUCTION FIRMWARE]
src_dir = dual_camera_lidar     ; Active Production Dual-Core Perception Engine v2.1.0

; [TEST & BENCHMARK FIRMWARE]
; src_dir = tests/lidar_test    ; Standalone 8x8 LiDAR visualizer & range benchmark
; src_dir = tests/camera_stream ; Pure OV2640 camera stream for YOLO (high FPS)
; src_dir = tests/v1_test_wired ; Standalone ToF ASCII radar & 3D object tracking
```

### Step 4: The Build Environment Explained
The pre-configured environment in `platformio.ini`:
```ini
[env:freenove_n16r8]
platform = espressif32
board = freenove_esp32_s3_wroom
framework = arduino

; 16MB Flash + 8MB Octal (OPI) PSRAM configuration
board_upload.flash_size = 16MB
board_upload.maximum_size = 16777216
board_build.flash_mode = qio
board_build.arduino.memory_type = qio_opi
board_build.partitions = default_16MB.csv

; Unflag default disabled CDC and enable Native USB-Serial/JTAG
build_unflags = 
    -DARDUINO_USB_CDC_ON_BOOT=0
build_flags = 
    -D BOARD_HAS_PSRAM
    -D ARDUINO_USB_MODE=0
    -D ARDUINO_USB_CDC_ON_BOOT=1

monitor_speed = 921600
upload_speed = 921600

lib_deps = 
    sparkfun/SparkFun VL53L5CX Arduino Library @ ^1.0.3
```

### Step 5: Build and Upload
#### Using GUI Icons (Status Bar):
1. **Build (Compile):** Click the **Checkmark icon `[✓]`** on the bottom toolbar. PlatformIO will download the SparkFun library and compile the code. Verify output displays `[SUCCESS]`.
2. **Upload (Flash):** Click the **Right Arrow icon `[→]`** on the bottom toolbar. PlatformIO will auto-detect the COM port (e.g. `COM7`), erase flash, and flash the firmware.
3. **Serial Monitor:** Click the **Plug icon `[🔌]`** on the bottom toolbar. Ensure the baud rate is set to `921600`.

#### Using Terminal / PowerShell:
From within `Hardware/Firmware/`:
```powershell
# Compile active firmware sketch
pio run

# Upload to ESP32-S3
pio run --target upload

# Open Serial Monitor at 921,600 baud
pio device monitor -b 921600
```
*(If PlatformIO CLI is run via uv: `uvx platformio run --target upload`)*

---

## 4. Arduino IDE 2.x Setup (Alternative)

If you prefer using the traditional Arduino IDE:

1. Install **Arduino IDE 2.x** from [arduino.cc](https://www.arduino.cc/).
2. Open **File → Preferences** and paste this into *Additional boards manager URLs*:
   ```
   https://espressif.github.io/arduino-esp32/package_esp32_index.json
   ```
3. Open **Tools → Board → Boards Manager**, search for **esp32** (by Espressif Systems), and install version `2.0.14` or newer.
4. Install Required Libraries:
   * Go to **Sketch → Include Library → Manage Libraries...**.
   * Search for **SparkFun VL53L5CX** and install the latest release.
5. Open any firmware sketch from `Hardware/Firmware/` (e.g., `Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino`).

### Arduino IDE Tools Menu Settings

| Setting | Value | Why it is Required |
|---|---|---|
| **Board** | **ESP32S3 Dev Module** | Core hardware architecture |
| **PSRAM** | **OPI PSRAM** | **Mandatory** — Camera DMA double-frame buffers reside in Octal PSRAM |
| **Flash Size** | **16MB (128Mb)** or **8MB** | Matches Freenove N16 module |
| **Partition Scheme** | **16M Flash (3MB APP/9.9MB FATFS)** or **8M with SPIFFS** | Allocates space for firmware and sensor calibration data |
| **Upload Speed** | **921600** | Maximum reliable programming speed |
| **USB CDC On Boot** | **Enabled** | Direct serial communication through native USB port |
| **Port** | Select active COM port (e.g., `COM7`) | Target communication interface |

---

## 5. Which USB Port to Use

The Freenove board features **two physical USB-C ports**:

| Port Name | Internal Hardware | CDC Setting | Recommended Usage |
|---|---|---|---|
| **USB / OTG** *(Native USB)* | Direct connection to ESP32-S3 USB-Serial/JTAG Controller | `USB CDC On Boot: Enabled` | **Recommended:** Native USB controller, 921,600+ baud streaming, zero external chip latency. |
| **UART** *(CH340 chip)* | Connected to ESP32-S3 UART0 via USB-to-UART bridge IC | `USB CDC On Boot: Disabled` | Fallback programming port. In Python listeners, set `DTR = False`. |

> [!TIP]
> Always close any open Serial Monitor before starting PC detection scripts. Windows limits serial COM port access to a single exclusive handle at a time.

---

## 6. Uploading & Bootloader Instructions

### Normal Upload Procedure
1. Plug the ESP32-S3 board into your PC via the **USB (native OTG)** port.
2. Ensure no Serial Monitor or Python scripts are currently reading the COM port.
3. In PlatformIO: Click **Upload `[→]`** (or run `pio run --target upload`).
   In Arduino IDE: Click the **Upload** arrow button.

### Manual Bootloader Mode (If Board is Not Detected)
If the upload tool outputs `A fatal error occurred: Could not open COMx` or hangs on `Connecting...`:
1. Press and hold down the physical **`BOOT`** button on the ESP32-S3.
2. While holding **`BOOT`**, press and release the **`RST` (Reset)** button once.
3. Release the **`BOOT`** button. The chip is now manually held in ROM bootloader mode.
4. Retry the upload command.
5. Once flashing completes, press the **`RST`** button once to boot the newly flashed firmware.

---

## 7. Onboard LED Diagnostic Guide (GPIO 2)

The blue status LED on `GPIO 2` provides immediate visual diagnostics:

| LED Behavior | System State | Diagnosis / Action |
|---|---|---|
| **5 rapid blinks at power-up** | Initialization | Board successfully powered and FreeRTOS tasks started |
| **Rapid toggling (~20-30 Hz)** | Active Normal Stream | Camera frames and LiDAR depth packets are actively streaming over USB |
| **Fast continuous blinking forever** | Camera Hardware Error | Camera init failed. Verify `OPI PSRAM` is enabled and re-seat the OV2640 ribbon cable |
| **Slow blinking (~0.4s interval)** | Sensor / Frame Drop | Frame capture timeout or I2C sensor bus stall |
| **Solid ON** | Proximity Alert | Obstacle detected within critical warning threshold (< 500 mm) |

---

## 8. Firmware Reference (`Hardware/Firmware/`)

All firmware source code is organized inside [`Hardware/Firmware/`](file:///Hardware/Firmware/):

| Firmware Path | Type | Active Core(s) | Primary Purpose | Baud Rate |
|---|---|---|---|---|
| **`dual_camera_lidar/`** | **Production (v2.1.0)** | **Core 0 + Core 1** | Simultaneous OV2640 camera streaming + VL53L5CX 8x8 ToF distance tracking with FreeRTOS thread safety. | `921600` |
| **`tests/lidar_test/`** | Test / Calibration | **Core 1** | Standalone 8×8 LiDAR benchmark streaming raw 64-zone depth matrices to the GUI visualizer. | `921600` |
| **`tests/camera_stream/`** | Test / Calibration | **Core 0** | Pure camera streamer optimized for high FPS YOLO object detection benchmarks. | `921600` |
| **`tests/v1_test_wired/`** | Test / Calibration | **Core 1** | Standalone 3D object tracking with real-time ASCII radar output in terminal. | `921600` / `115200` |

### Dual-Core Packet Architecture
In `dual_camera_lidar`:
* **Camera stream:** `[4-byte little-endian length][raw JPEG payload bytes]`.
* **LiDAR telemetry:** High-speed interleaved 6-byte binary packet:
  ```text
  [0xAA] [0x55] [Dist_LowByte] [Dist_HighByte] [Status_Byte] [0x5A]
  ```
  Where `Dist = (Dist_HighByte << 8) | Dist_LowByte` in millimeters.

---

## 9. PC Environment Setup

1. Install **Python 3.9+** on your Windows PC (ensure *Add python.exe to PATH* is checked during installation).
2. Open PowerShell in the project root directory and install dependencies:
   ```powershell
   pip install -r requirements.txt
   ```
   *(Or install manually: `pip install -U ultralytics opencv-python pyserial numpy`)*
3. Identify your active COM port:
   * Open **Device Manager → Ports (COM & LPT)**.
   * Look for **USB Serial Device (COMx)** or **USB-SERIAL CH340 (COMx)**.
   * Verify your Python scripts are set to `PORT = "COM7"` (or your designated port number).

---

## 10. PC Software Suite & Scripts

All PC processing and visualization scripts reside in the [`PC-test/`](file:///PC-test/) directory.

### Available Scripts

#### 1. Main Navigation HUD + YOLOv8n (`PC-test/yolo8-code.py`)
Streams HVGA camera frames from the ESP32-S3, performs real-time YOLOv8n object detection, and renders proximity bounding boxes and obstacle warnings.
```powershell
python "PC-test\yolo8-code.py"
```

#### 2. YOLO26n Navigation HUD (`PC-test/yolo26-code.py`)
Identical interface powered by the latest Ultralytics YOLO26 architecture.
```powershell
python "PC-test\yolo26-code.py"
```

#### 3. Standalone 8×8 LiDAR Heatmap Visualizer (`PC-test/lidar_visualizer.py`)
Interactively renders the 64-zone VL53L5CX depth matrix with color-coded distance heatmaps (Red = Danger, Green = Clear) and numerical zone distance metrics.
*Requires flashing `Hardware/Firmware/tests/lidar_test` first.*
```powershell
python "PC-test\lidar_visualizer.py"
```

#### 4. Terminal-Only LiDAR Matrix Monitor (`PC-test/test_lidar_cli.py`)
Lightweight command-line tool printing live 8×8 distance matrices directly in your PowerShell terminal without requiring OpenCV GUI windows.
```powershell
python "PC-test\test_lidar_cli.py"
```

#### 5. Sensor Telemetry & ASCII Radar (`PC-test/test_sensor.py`)
Parses tracking telemetry ($X$, $Y$, $Z$ centroid offsets) and displays live ASCII radar visualization.
```powershell
python "PC-test\test_sensor.py"
```

### Hotkeys in GUI Windows
* **`q`**: Gracefully quit and release the serial port.
* **`f`**: Toggle fullscreen mode.

---

## 11. Troubleshooting & Diagnostics

| Problem | Root Cause | Solution |
|---|---|---|
| **"0 bytes coming from ESP32!"** | Incorrect COM port or `DTR` signal missing on Native USB | 1. Press **`RST`** on the board.<br>2. Set `DTR = True` in your Python script if connecting via Native USB.<br>3. Ensure `USB CDC On Boot: Enabled` in firmware. |
| **"Cannot open COMx: Access is denied"** | COM port held by another process | Close any open Serial Monitors in VS Code or Arduino IDE. Re-plug the board if the handle remains locked. |
| **COM port changed after upload** | Native USB re-enumeration | When the chip reboots from bootloader mode into application mode, Windows assigns a new COM port. Check Device Manager and update `PORT`. |
| **LED blinks fast and endlessly** | Camera initialization failure | 1. In Arduino IDE: Ensure **PSRAM → OPI PSRAM** is selected.<br>2. In PlatformIO: Ensure `board_build.arduino.memory_type = qio_opi`.<br>3. Carefully unlatch and reseat the OV2640 camera ribbon cable. |
| **`VL53L5CX sensor not detected!`** | I2C communication failure | 1. Check wiring: `SDA` to **GPIO 21**, `SCL` to **GPIO 47**.<br>2. Check `3V3` and `GND` connections.<br>3. Keep jumper wires under 20 cm for clean 400 kHz clock edges. |
| **Garbled or torn camera stream** | Baud rate mismatch | Ensure `BAUD = 921600` in the Python script matches `SERIAL_BAUD = 921600` in firmware. |
| **Blurry camera image** | Manual lens out of focus | Gently twist the OV2640 outer lens barrel to adjust focal distance. Ensure sufficient ambient lighting. |
| **Low inference FPS** | GPU / CPU bottleneck | Lower `IMG_SIZE` to `320` in the Python script or run with CUDA acceleration enabled. |

---

## 12. Quick Reference Summary

| Parameter | Specification | Notes |
|---|---|---|
| **Microcontroller** | ESP32-S3 (Dual-Core LX7 @ 240 MHz) | Core 0: Video / Core 1: LiDAR & I2C |
| **Memory** | 16MB Quad SPI Flash, 8MB Octal OPI PSRAM | Mandatory for double-buffered camera DMA |
| **Camera Sensor** | OV2640 (2-Megapixel) | HVGA 480×320 @ ~30 FPS (JPEG Quality 10) |
| **LiDAR Sensor** | VL53L5CX 8×8 ToF Array | 64 zones, 45° FoV, 15 Hz sampling |
| **I2C Bus** | SDA: GPIO 21 \| SCL: GPIO 47 | 400 kHz Fast Mode |
| **Status LED** | GPIO 2 | Blue LED: boot blinks, stream toggles, proximity alerts |
| **Serial Protocol** | 921,600 baud, 8N1 | Native USB-Serial/JTAG CDC |
| **Camera Packet** | `[4-byte len][JPEG payload]` | Little-endian byte order |
| **LiDAR Packet** | `[0xAA][0x55][Z_lo][Z_hi][status][0x5A]` | High-speed binary telemetry |
