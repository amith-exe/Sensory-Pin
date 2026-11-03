# Sensory-Pin 📌

**Sensory-Pin** is an assistive wearable device designed for real-time spatial awareness, obstacle tracking, and environment perception. It combines an **ESP32-S3** microcontroller, an **8×8 Multizone Time-of-Flight (ToF)** distance sensor (**VL53L5CX**), and PC-side **YOLO vision processing**.

---

## 🚀 Key Features

* **3D Spatial Tracking:** 8×8 multizone matrix (64 distance zones) across a 45° Field of View.
* **Sub-Zone Centroid Positioning:** Computes real-world 3D millimeter coordinates $(X, Y, Z)$ and direction sectors (`[Top-Left]`, `[Mid-Center]`, etc.).
* **Freenove ESP32-S3 N16R8 Support:** Pre-configured PlatformIO environment utilizing 16MB Flash, 8MB Octal (OPI) PSRAM, and Hardware USB-Serial/JTAG CDC.
* **Non-Conflicting Pinout:** Dedicated I2C pins (`GPIO 21` SDA, `GPIO 47` SCL) that avoid camera pins, enabling ToF ranging and OV2640 camera streaming to run simultaneously.
* **Live ASCII Radar & Telemetry:** Instant visual feedback in the Serial Monitor and terminal.
* **Dual Computer Vision Integration:** Ready-to-run PC-side listeners for **YOLOv8** and **YOLO26**.

---

## 📁 Repository Structure

```text
Sensory-Pin/
├── .github/
│   └── CODEOWNERS                     # Repository code ownership
├── .gitignore                         # Build and cache ignore rules
├── LICENSE.md                         # MIT License
├── README.md                          # Quick start documentation
├── PROJECT_DOCUMENTATION.md           # Comprehensive technical architecture & deep dive
│
├── Hard wear/                         # Hardware documentation, tools & firmware
│   ├── datasheets/                    # Sensor component datasheets
│   │   ├── VL53L5CX_Datasheet.pdf
│   │   └── VL53L5CX_User_Manual.pdf
│   │
│   ├── Firmware/                      # PlatformIO firmware project
│   │   ├── platformio.ini             # PlatformIO build & board configuration
│   │   ├── PLATFORMIO_USER_GUIDE.md   # Step-by-step flashing & testing guide
│   │   ├── camera_stream/
│   │   │   └── camera_stream.ino      # Pure camera streamer for PC YOLO (32+ FPS)
│   │   ├── dual_camera_lidar/
│   │   │   └── dual_camera_lidar.ino  # Dual-core Camera + ToF distance streamer (Production)
│   │   ├── lidar_test/
│   │   │   └── lidar_test.ino         # Standalone 8x8 LiDAR depth visualizer firmware
│   │   └── v1_test_wired/
│   │       └── v1_test_wired.ino      # ToF-only 3D tracking & centroid firmware code
│   │
│   ├── hard_wear_setup_guide.md       # Camera streamer & YOLO hardware setup guide
│   └── test_sensor.py                 # PC Python script for live telemetry monitoring
│
└── PC-test/                           # PC-side computer vision & visualizer scripts
    ├── yolo8-code.py                  # Real-time YOLOv8 object detection + assistive HUD
    ├── yolo26-code.py                 # Real-time YOLO26 object detection listener
    ├── lidar_visualizer.py            # Standalone 8x8 LiDAR GUI depth heatmap & range tester
    └── test_lidar_cli.py              # Terminal-only 8x8 ASCII matrix live tester
```

---

## 🔌 Hardware Wiring

| Sensor Pin (VL53L5CX) | ESP32-S3 Pin | Function |
|---|---|---|
| **SDA** | **GPIO 21** | I2C Data |
| **SCL** | **GPIO 47** | I2C Clock (400 kHz Fast Mode) |
| **VIN / 3V3** | **3V3** | 3.3V Power |
| **GND** | **GND** | Ground |
| *(On-board LED)* | **GPIO 2** | Active-high object indicator & status |

---

## ⚡ Quick Start

### 1. Build and Flash Firmware (PlatformIO)

Open the `Hard wear/Firmware` folder in VS Code with PlatformIO, or run via terminal:

```powershell
cd "Hard wear\Firmware"
pio run --target upload
```

*(See [PLATFORMIO_USER_GUIDE.md](Hard%20wear/Firmware/PLATFORMIO_USER_GUIDE.md) for full instructions).*

### 2. Test Real-Time Telemetry

Run the standalone python monitor to observe live object tracking and the 8×8 ASCII radar:

```powershell
python "Hard wear\test_sensor.py"
```

**Example Output:**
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

### 3. Run YOLO Vision Streamers

Follow the instructions in [hard_wear_setup_guide.md](Hard%20wear/hard_wear_setup_guide.md) to stream video frames to the PC and run YOLO object detection:

```powershell
python "PC-test\yolo8-code.py"
```

---

## 📄 License

This project is licensed under the MIT License - see [LICENSE.md](LICENSE.md) for details.

