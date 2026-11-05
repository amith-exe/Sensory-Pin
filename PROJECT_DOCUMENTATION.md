# Sensory-Pin: Comprehensive Project Documentation & Technical Architecture

---

## 📌 Executive Summary

**Sensory-Pin** is an assistive wearable computing device engineered to provide real-time spatial awareness, obstacle identification, and millimeter-precision proximity warnings for **deaf-blind and visually impaired individuals**. 

Worn as a lightweight smart pin on clothing (e.g., chest pocket or lapel), Sensory-Pin merges **edge computer vision** with an **8×8 Multizone Time-of-Flight (ToF) LiDAR sensor** to create an intuitive spatial map of the wearer's surroundings. The system detects people, doors, chairs, stairs, and approaching obstacles, maps their exact distance and directional sector (`[LEFT]`, `[CENTER]`, `[RIGHT]`), and categorizes proximity into actionable safety zones:

* 🚨 **Critical Contact / Too Close:** $< 3\text{ cm}$ (Immediate touch / collision boundary)
* 🔴 **Danger Zone:** $< 50\text{ cm}$ (Immediate personal buffer)
* 🟡 **Caution Zone:** $50\text{ cm} - 100\text{ cm}$ (Approaching obstacle)
* 🟢 **Safe Range:** $1.0\text{ m} - 3.5\text{ m}$ (Clear walking corridor)
* 🔵 **Clear:** $> 3.5\text{ m}$ (No obstacles detected)

---

## 🏗️ System Architecture & Data Flow

```text
+-----------------------------------------------------------------------------------+
|                            FREENOVE ESP32-S3 WROOM                                |
|                                                                                   |
|   +------------------------------------+   +------------------------------------+ |
|   |         CORE 0 (FreeRTOS)          |   |               CORE 1               | |
|   |   ST VL53L5CX 8x8 Multizone ToF    |   |     OV2640 Camera Capture Loop     | |
|   |                                    |   |                                    | |
|   | • 64 Distance Zones (45° FoV)      |   | • QVGA Resolution (320x240)        | |
|   | • 15 Hz Sampling Rate              |   | • JPEG Compression (Quality 12)    | |
|   | • I2C Port 0 (SDA=21, SCL=47)      |   | • DVP Parallel Bus (GPIO 4-18)     | |
|   | • Sub-zone Centroid Tracking       |   | • SCCB Camera Bus on I2C Port 1    | |
|   | • Atomically writes distance to:   |   | • 32+ FPS Real-time Stream         | |
|   |   `g_closest_dist_mm`              |   |                                    | |
|   +-----------------+------------------+   +-----------------+------------------+ |
|                     |                                        |                    |
|                     +--------------------+-------------------+                    |
|                                          |                                        |
|                          Synchronized Frame Packet Assembler                      |
|                 [ 4-byte JPEG Length ] [ 2-byte Distance (mm) ] [ Raw JPEG ]     |
|                                          |                                        |
|                       Native USB-Serial / CDC @ 921,600 Baud                      |
+------------------------------------------+----------------------------------------+
                                           | USB Cable
                                           v
+-----------------------------------------------------------------------------------+
|                                  PC RUNTIME                                       |
|                                                                                   |
|  • Packet Demuxer: Extracts JPEG Image and ToF Millimeter Distance                |
|  • Neural Engine:  YOLOv8n (Nano PyTorch Model) Real-time Object Detection        |
|  • Spatial Mapper: Aligns Camera 2D Bounding Boxes with LiDAR 3D Sectors          |
|  • Assistive HUD:  Renders Real-time Navigation Banner & Color-coded Proximity    |
+-----------------------------------------------------------------------------------+
```

---

## ⚡ The Dual-Core Synchronization (`dual_camera_lidar.ino`)

The firmware leverages the dual-core Xtensa LX7 processor of the ESP32-S3 to prevent camera capture and I2C LiDAR ranging from blocking each other:

### 1. Core 0: Background ToF LiDAR Worker
* **Task:** `tofBackgroundWorker` pinned to Core 0 with an 8 KB stack.
* **Operation:** 
  - Polls `tof_sensor.isDataReady()` at 15 Hz.
  - Fetches the 64-zone matrix (`measurementData.distance_mm[64]`).
  - Evaluates validity codes (`status == 5, 6, 9, 0, 4, 10, 12, 13`) across valid distances ($10\text{ mm}$ to $3500\text{ mm}$).
  - Computes the minimum distance of the closest obstacle.
  - Atomically updates `volatile uint16_t g_closest_dist_mm`.

### 2. Core 1: Camera Acquisition & Transmission Loop
* **Operation:**
  - Continuously calls `esp_camera_fb_get()` from the high-speed DMA/PSRAM buffer.
  - Takes the latest `g_closest_dist_mm` reading from Core 0.
  - Emits a **6-byte little-endian header**:
    * Bytes 0–3: `uint32_t jpeg_len` (Length of the following JPEG payload).
    * Bytes 4–5: `uint16_t dist_mm` (Exact distance to the closest obstacle).
  - Emits the raw JPEG image bytes directly into the USB CDC FIFO.
  - Returns the frame buffer via `esp_camera_fb_return(fb)`.

### 3. Protocol Efficiency
By packing distance metadata directly into the image header, the PC receives perfectly synchronized camera vision and LiDAR range in a **single USB transfer** with zero serialization latency.

---

## 🛠️ Key Technical Challenges & Breakthrough Solutions

### 1. Camera Low FPS & High Latency Fix (Restored 32+ FPS)
* **The Problem:** The camera video dropped from 30 FPS down to 14 FPS with severe visual lag (~500ms).
* **Root Cause:** A baud rate mismatch (460,800 baud vs 921,600 baud) throttled transmission bandwidth, causing unread frames to accumulate in the Windows serial reception queue.
* **The Fix:**
  1. Standardized baud rate to **`921,600 baud`** across `platformio.ini`, `dual_camera_lidar.ino`, and `PC-test/yolo8-code.py`.
  2. Implemented active serial buffer flushing on the PC listener: whenever `ser.in_waiting > 12000`, older backlogged bytes are flushed so only the freshest frame is passed to YOLO.
* **Outcome:** Live verified frame rate achieved **32+ FPS**.

---

### 2. The Hardware I2C Port Conflict (Distance Dropping to 0 mm)
* **The Problem:** The LiDAR sensor measured distance on startup, but as soon as the camera began streaming, the distance permanently dropped to `0 mm` ("Clear").
* **Root Cause:** The ESP32-S3 has two physical I2C hardware peripherals (`I2C_NUM_0` and `I2C_NUM_1`). Arduino's `Wire` library defaults to port 0 on pins 21 and 47. However, the ESP32 camera driver (`esp_camera_init`) also defaulted its SCCB configuration channel to `I2C_NUM_0`, silently seizing the bus and breaking the ToF connection.
* **The Fix:**
  1. Configured the camera driver explicitly to use port 1:
     ```cpp
     config.sccb_i2c_port = 1; // Dedicated to OV2640 SCCB
     ```
  2. Initialized the camera driver **before** invoking `Wire.begin(21, 47, 400000)`.
* **Outcome:** Clean hardware isolation. Core 0 and Core 1 operate in complete parallelism without bus lockups.

---

### 3. Near-Field Detection & The Optical Dead Zone (<3 cm)
* **The Problem:** Bringing a hand very close to the sensor caused distance numbers to vanish and revert to "Clear / Out of Range".
* **Root Cause:**
  1. *Software Filter:* `MIN_VALID_DIST_MM` was set to $30\text{ mm}$ ($3\text{ cm}$), discarding all readings below 3 cm. Additionally, only status codes `5, 6, 9, 0` were accepted, while close-proximity skin reflections trigger codes `4, 10, 12, 13`.
  2. *Hardware Physics:* The VL53L5CX has two optical windows (VCSEL transmitter and SPAD receiver) separated by ~2mm. Below $2\text{ cm}$, the two optical cones don't fully overlap (parallax dead zone), or the SPAD array saturates.
* **The Fix:**
  1. Lowered `MIN_VALID_DIST_MM` to **$10\text{ mm}$ ($1.0\text{ cm}$)**.
  2. Expanded accepted status codes to include near-field codes (`4, 10, 12, 13`).
  3. Added an explicit **`< 3 cm` / `CRITICAL CONTACT`** indicator in the firmware, visualizer, and YOLO HUD so close obstacles never drop to "Clear".

---

## 📂 Firmware Options in PlatformIO

The project configuration in `Hardware/Firmware/platformio.ini` allows switching between production and test firmware targets by changing `src_dir`:

```ini
[platformio]
# [PRODUCTION FIRMWARE]
src_dir = dual_camera_lidar     # Dual-Core Perception Engine v2.1.0-RELEASE

# [TEST & BENCHMARK FIRMWARE]
# src_dir = tests/lidar_test    # Standalone 8x8 LiDAR Heatmap & Range Tester
# src_dir = tests/camera_stream # Single-Core OV2640 Camera Streamer
# src_dir = tests/v1_test_wired # Standalone ToF ASCII Radar & Telemetry
```

| Firmware | Path | Function |
|---|---|---|
| **Dual-Core Production** | `dual_camera_lidar/dual_camera_lidar.ino` | Production v2.1.0: Runs OV2640 (Core 1) + VL53L5CX (Core 0) in sync at 921,600 baud. |
| **Standalone LiDAR Tester** | `tests/lidar_test/lidar_test.ino` | Dedicated 8x8 multizone testing firmware. Streams binary packets for the GUI visualizer and ASCII tables for Serial Monitor. |
| **Single-Core Camera** | `tests/camera_stream/camera_stream.ino` | Pure camera streaming firmware for testing camera alone at 30+ FPS. |
| **Wired ASCII Radar** | `tests/v1_test_wired/v1_test_wired.ino` | ASCII radar visualizer and 3D centroid calculator. |

---

## 🖥️ PC Software Suite

### 1. `PC-test/yolo8-code.py` (Assistive Navigation HUD)
* Connects to the ESP32-S3 over USB (`921,600 baud`).
* Runs real-time inference using the **YOLOv8n** nano neural network.
* Overlays a high-contrast assistive HUD:
  - Identifies target obstacle (e.g. `PERSON`, `CHAIR`, `DOOR`).
  - Identifies horizontal direction: `[LEFT]`, `[CENTER]`, `[RIGHT]`.
  - Displays millimeter and centimeter distance from the LiDAR.
  - Color-coded proximity warning banners with audio-visual alerts.

### 2. `PC-test/lidar_visualizer.py` (Standalone LiDAR Matrix Window)
* A dedicated 780×620 OpenCV window for hardware calibration and testing.
* **8×8 Depth Heatmap:** Displays distance in cm inside every one of the 64 zones.
* **Target Crosshair Reticle:** Tracks the sub-pixel centroid of the obstacle.
* **Range Envelope Diagnostics:** Records all-time Minimum and Maximum observed distance.
* **Analog Range Gauge:** Dynamic 0 to 3.5 m visual bar meter.

### 3. `PC-test/test_lidar_cli.py` (Terminal Tester)
* Lightweight CLI script that displays real-time 8×8 ASCII matrix tables directly in PowerShell without requiring OpenCV.

---

## 🔌 Complete Hardware Pinout

![Freenove ESP32-S3 WROOM Pinout](Hardware/pinouts/freenove_esp32_s3_pinout.jpg)

*(For an exhaustive engineering deep-dive on memory, DVP parallel bus, DMA transfers, I2C firmware upload, and wireless migration, see [`Hardware/HARDWARE_ARCHITECTURE_GUIDE.md`](Hardware/HARDWARE_ARCHITECTURE_GUIDE.md)).*

| Peripheral | Board Pin (ESP32-S3) | Function / Notes |
|---|---|---|
| **VL53L5CX SDA** | **GPIO 21** | I2C Serial Data (`Wire` Port 0) |
| **VL53L5CX SCL** | **GPIO 47** | I2C Serial Clock (400 kHz Fast Mode) |
| **VL53L5CX VCC** | **3V3** | 3.3V Regulated Power Supply |
| **VL53L5CX GND** | **GND** | System Ground |
| **Status Indicator** | **GPIO 2** | Active-High Visual Alert & Heartbeat LED |
| **OV2640 SIOD** | **GPIO 4** | Camera SCCB Data (I2C Port 1) |
| **OV2640 SIOC** | **GPIO 5** | Camera SCCB Clock (I2C Port 1) |
| **OV2640 XCLK** | **GPIO 15** | Master Clock (20 MHz / 10 MHz) |
| **OV2640 DVP Bus** | **GPIO 11–18, 8–10** | D0–D7, VSYNC, HREF, PCLK |

---

## 🏃 Quick Execution Commands

### To Flash Dual-Core Firmware:
```powershell
uvx platformio run -d "Hardware\Firmware" --target upload --upload-port COM7
```
*(Press `RST` once on the ESP32-S3 board after flashing completes).*

### To Run the Assistive Vision & Navigation HUD:
```powershell
python "PC-test\yolo8-code.py"
```

### To Run the Standalone LiDAR Testing Window:
```powershell
python "PC-test\lidar_visualizer.py"
```

### To Run the Mobile App (Flutter / Android):
```powershell
cd mobile_app
& "C:\flutter\bin\flutter.bat" run
```

---

## 📱 Mobile Architecture (`mobile_app/`) — v1.0.0-alpha

The Android companion application written in Flutter / Dart allows the Sensory-Pin wearable to function untethered from a PC:

1. **Wired USB-OTG Serial Stream:** Connects to the ESP32-S3 over a USB-C OTG cable at `921,600 baud`. Decodes the synchronized 6-byte header `[4B length][2B distance_mm][raw JPEG bytes]` with automatic zero-jitter ring buffering.
2. **On-Device YOLO Model Execution:** Allows the user to select between **YOLOv8 Nano** (COCO 80 classes) and **YOLO26 Nano** prior to launching perception or switch dynamically.
3. **Dual Source Perception:** Seamlessly toggle between the ESP32-S3 USB stream and the smartphone's **Inbuilt Camera** for standalone algorithm verification and camera benchmarking.
4. **Spatial Proximity HUD:** Custom vector painter rendering corner brackets, class labels, and attaching physical distance tags to central path obstacles.
5. **Tactile Haptic Alerts:** Actuates device vibration motors when obstacles enter the critical safety zone ($<50\text{ cm}$).

---

## 📜 Future Roadmap & Enhancements
1. **Haptic Actuator Grid:** Connect a 3×3 ERM vibration motor matrix to translate the 8×8 LiDAR sectors directly to tactile sensations on the user's chest or belt.
2. **Audio Spatializer:** Generate 3D binaural directional audio tones (Left ear vs. Right ear pitch) indicating obstacle bearing and proximity.
3. **On-Device Edge Inference:** Deploy quantized INT8 YOLO models directly onto ESP32-S3 Octal PSRAM using the ESP-NN vector acceleration instructions.

