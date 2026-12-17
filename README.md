# Sensory-Pin 📌

**Sensory-Pin** is an assistive wearable computing device designed to provide real-time spatial awareness, obstacle tracking, and environment perception for **deaf-blind and visually impaired individuals**.

It pairs a **Freenove ESP32-S3** microcontroller with an **STMicroelectronics VL53L5CX 8×8 Multizone Time-of-Flight (ToF) LiDAR sensor** and an **OV2640 camera**, streaming synchronized depth and video to PC-side **YOLOv8 edge neural vision**.

---

## 🚀 Key Features

* **Dual-Core FreeRTOS Architecture:** Core 1 runs the 30+ FPS camera capture loop while Core 0 simultaneously samples the 64-zone ToF LiDAR at 15 Hz without bus collision or latency.
* **3D Spatial Tracking & Direction:** 8×8 multizone matrix (64 distance zones) across a 45° Field of View with sub-zone centroid tracking (`[LEFT]`, `[CENTER]`, `[RIGHT]`, `[TOP]`, `[BOTTOM]`).
* **Millimeter-Accurate Proximity Warning HUD:** High-contrast assistive navigation overlay categorizing proximity into Color-Coded Zones (Danger $<50\text{ cm}$, Caution $50-100\text{ cm}$, Safe $>100\text{ cm}$, and Critical Contact $<3\text{ cm}$).
* **Hardware-Isolated I2C Buses:** OV2640 camera uses internal SCCB on I2C Port 1, leaving I2C Port 0 (`GPIO 21` SDA, `GPIO 47` SCL) dedicated to high-speed 400 kHz ToF communication.
* **Standalone 8×8 LiDAR Visualizer:** Dedicated 780×620 GUI heatmap visualizer with individual zone distance labels, obstacle crosshair tracking, and range envelope gauges.
* **One-Click Multi-Firmware Profiles:** PlatformIO configuration supporting Dual-Core, Standalone LiDAR, Single-Core Camera, and Legacy ToF Radar modes.

---

## 📁 Repository Structure

```text
Sensory-Pin/
├── .github/
│   └── CODEOWNERS                     # Repository code ownership
├── .gitignore                         # Build and cache ignore rules
├── AGENTS.md                          # AI agent rules, invariants & commit conventions
├── LICENSE.md                         # MIT License
├── README.md                          # Quick start & repository overview
├── requirements.txt                   # PC Python dependencies
│
├── docs/                              # Project technical & user documentation
│   ├── TEAM_CONTEXT.md                # Teammate onboarding, ONNX setup & dev workflow
│   ├── NEXT_PHASE_PLAN.md             # User/Developer UI, Call, Maps, Gemini & Switch flows
│   ├── PROJECT_DOCUMENTATION.md       # Comprehensive technical architecture & deep dive
│   ├── HARDWARE_ARCHITECTURE_GUIDE.md # Deep-dive on RAM, DMA, I2C, DVP, USB & Wireless roadmap
│   ├── hardware_setup_guide.md        # Arduino IDE & ESP32-S3 hardware setup guide
│   ├── PLATFORMIO_USER_GUIDE.md       # Step-by-step flashing & testing guide
│   └── MODEL_DETECTION_CLASSES.md     # Complete list of 80 supported YOLO detection classes
│
├── Hardware/                          # Hardware pinouts, datasheets & firmware
│   ├── pinouts/                       # Board pinout diagrams
│   │   └── freenove_esp32_s3_pinout.jpg
│   ├── datasheets/                    # Sensor component datasheets
│   │   ├── VL53L5CX_Datasheet.pdf
│   │   └── VL53L5CX_User_Manual.pdf
│   │
│   └── Firmware/                      # PlatformIO firmware project
│       ├── platformio.ini             # PlatformIO build & board configuration
│       │
│       ├── dual_camera_lidar/         # [PRODUCTION] Dual-Core Camera + ToF distance v2.1.0
│       │   └── dual_camera_lidar.ino
│       │
│       └── tests/                     # Test & calibration firmware
│           ├── lidar_test/            # Standalone 8x8 LiDAR testing & heatmap firmware
│           │   └── lidar_test.ino
│           ├── camera_stream/         # Pure camera streamer for PC YOLO (32+ FPS)
│           │   └── camera_stream.ino
│           └── v1_test_wired/         # ToF-only 3D tracking & ASCII radar
│               └── v1_test_wired.ino
│
├── mobile_app/                        # Flutter Android App (v1.0.0-alpha)
│   ├── android/                       # Android USB-Host & Camera permissions
│   ├── assets/labels/                 # COCO 80 class labels
│   ├── lib/
│   │   ├── controllers/               # Provider state management (PerceptionController)
│   │   ├── models/                    # StreamFrame, DetectionResult, AppConfig
│   │   ├── services/                  # USB OTG Serial (921.6K), Phone Camera, YOLOv8/26, Haptics
│   │   └── ui/                        # HUD Screens (Home, PerceptionHUD) & Custom Painters
│   └── pubspec.yaml                   # Dependencies (usb_serial, camera, provider)
│
└── PC-test/                           # PC-side computer vision & visualizer tools
    ├── yolo8-code.py                  # Real-time YOLOv8 object detection + Assistive HUD
    ├── yolo26-code.py                 # Real-time YOLO26 object detection listener
    ├── lidar_visualizer.py            # Standalone 8x8 LiDAR GUI depth heatmap & range tester
    ├── test_lidar_cli.py              # Terminal-only 8x8 ASCII matrix live tester
    └── test_sensor.py                 # Standalone Python live test monitor
```

---

## 🔌 Hardware Wiring

| Peripheral / Sensor Pin | ESP32-S3 Pin | Function / Description |
|---|---|---|
| **VL53L5CX SDA** | **GPIO 21** | I2C Data Line (`Wire` Port 0) |
| **VL53L5CX SCL** | **GPIO 47** | I2C Clock Line (400 kHz Fast Mode) |
| **VL53L5CX VCC** | **3V3** | 3.3V Power Supply |
| **VL53L5CX GND** | **GND** | System Ground |
| **Status LED** | **GPIO 2** | Proximity Alert Feedback & Heartbeat |
| **OV2640 SIOD** | **GPIO 4** | Camera SCCB Data (I2C Port 1) |
| **OV2640 SIOC** | **GPIO 5** | Camera SCCB Clock (I2C Port 1) |
| **OV2640 XCLK** | **GPIO 15** | Master Camera Clock (20 MHz) |
| **OV2640 DVP Bus** | **GPIO 11–18, 8–10** | D0–D7, VSYNC, HREF, PCLK |

---

## ⚡ Quick Start

### 1. Install PC Dependencies

Install all required Python packages for computer vision, PyTorch inference, and serial communication:

```powershell
pip install -r requirements.txt
```

---

### 2. Build and Flash Firmware (PlatformIO)

To flash the active dual-core production firmware:

```powershell
cd "Hardware\Firmware"
pio run --target upload
```

*(Or using uv: `uvx platformio run -d "Hardware\Firmware" --target upload`)*

> [!NOTE]
> After flashing completes, press the physical **`RST` (Reset)** button on your ESP32-S3 board once to boot into the application.

---

### 3. Run the Real-Time Assistive Vision HUD

Launch the real-time YOLOv8 object detection stream with integrated LiDAR proximity HUD:

```powershell
python "PC-test\yolo8-code.py"
```

* **Keyboard Controls:** Press **`f`** to toggle full screen, **`q`** to quit.

---

### 4. Run the Standalone LiDAR Testing Visualizer

To test the VL53L5CX sensor range ($30\text{ mm}$ to $3500\text{ mm}$), $8\times 8$ matrix heatmap, and obstacle crosshair tracking without camera overhead:

1. In `Hardware/Firmware/platformio.ini`, set `src_dir = tests/lidar_test`.
2. Upload the firmware to the board.
3. Run the visualizer:
   ```powershell
   python "PC-test\lidar_visualizer.py"
   ```
* **Keyboard Controls:** Press **`r`** to reset min/max range test records, **`q`** to quit.

---

### 5. Run the Sensory-Pin Mobile App (Android / Flutter)

The **Sensory-Pin Mobile App** (`v1.0.0-alpha`) connects your Android phone directly to the ESP32-S3 over USB-C OTG cable or tests YOLO on the phone's inbuilt camera:

1. Connect your Android phone via USB to your PC.
2. From the `mobile_app` folder, launch the app:
   ```powershell
   cd mobile_app
   & "C:\flutter\bin\flutter.bat" run
   ```
3. In the app:
   - Select your preferred YOLO model (**YOLOv8 Nano** or **YOLO26 Nano**).
   - Choose your video source (**ESP32-S3 Wired OTG** or **Phone Inbuilt Camera**).
   - Tap **START HARDWARE & PERCEPTION** to open the real-time HUD with obstacle bounding boxes and color-coded LiDAR distance warnings.

---

## 📖 In-Depth Technical Documentation

* 👉 **[Team Context & Onboarding (`TEAM_CONTEXT.md`)](docs/TEAM_CONTEXT.md)** & **[Agent Rules (`AGENTS.md`)](AGENTS.md)**:
  - `dev` vs `main` branching rules, strict firmware permission policy, and agent commit status format
  - Step-by-step setup to export missing `.onnx` models after cloning and test without hardware

* 👉 **[Next Phase Plan & User Flows (`NEXT_PHASE_PLAN.md`)](docs/NEXT_PHASE_PLAN.md)**:
  - End-User UI vs `Developer Mode`, Phone Call handling, Google Maps vibration navigation, Gemini Room Describe, and Hardware Switch state matrix

* 👉 **[Supported Object Detection Classes (`MODEL_DETECTION_CLASSES.md`)](docs/MODEL_DETECTION_CLASSES.md)**:
  - Complete breakdown of all **80 COCO (*Common Objects in Context*) classes** detected by **YOLOv8 Nano** & **YOLO26 Nano**
  - Navigation-critical obstacle categories (`person`, `chair`, `bench`, `dining table`, vehicles, street hazards)
  - What is not yet supported (`wall`, `door`, `stairs`) and upcoming custom/LiDAR plans

* 👉 **[Hardware Architecture & Engineering Guide](docs/HARDWARE_ARCHITECTURE_GUIDE.md)**:
  - Freenove ESP32-S3 verified pinout & collision-free bus layout
  - Memory breakdown (SRAM vs PSRAM vs Flash & why PSRAM is strictly required)
  - Camera DVP 8-bit parallel bus, DMA engine, and SCCB protocol mechanics
  - VL53L5CX I2C communication, 86 KB ST firmware upload, and dual-port isolation
  - USB CDC packet structure and wired transfer pipeline
  - Full wireless migration roadmap (Wi-Fi WebSocket, ESP-NOW tactile network, LiPo power)

* 👉 **[Project Technical Architecture](docs/PROJECT_DOCUMENTATION.md)**:
  - Dual-Core FreeRTOS scheduling and atomic synchronization
  - Camera low-FPS queue backlog resolution and I2C conflict fixes
  - Near-field ($<3\text{ cm}$) optical dead zone physics and solutions
  - Millimeter coordinate transformation and sub-zone centroid mathematics

* 👉 **[Hardware Setup Guide](docs/hardware_setup_guide.md)** & **[PlatformIO User Guide](docs/PLATFORMIO_USER_GUIDE.md)**

---

## 📄 License

This project is licensed under the MIT License - see [LICENSE.md](LICENSE.md) for details.
