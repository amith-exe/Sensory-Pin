# Sensory-Pin

**Sensory-Pin** is a chest-mounted assistive wearable built to give **deaf-blind and visually impaired users** real-time obstacle detection, millimeter-range depth tracking, and tactile proximity alerts on the go.

The wearable pairs a **Freenove ESP32-S3 WROOM (N16R8)** microcontroller, an **OV2640 camera**, and an **STMicroelectronics VL53L5CX 8x8 Time-of-Flight (ToF) LiDAR sensor**, streaming synchronized video frames and millimeter distance telemetry over **wired USB-C OTG (`921,600 baud`)** directly to a **standalone Android companion app** running on-device **YOLO object detection** (`YOLOv8 Nano` and `YOLO26 Nano` via ONNX Runtime).

> [!NOTE]
> **Project Scope:** Sensory-Pin is an academic proof-of-concept implementation built to explore wearable assistive technology and demonstrate practical engineering skills across dual-core embedded systems, ToF LiDAR sensor fusion, on-device edge AI, and mobile app development.

---

## System Overview

```text
+-----------------------------------------------------------------------------+
|                    FREENOVE ESP32-S3 WROOM (WEARABLE PIN)                   |
|                                                                             |
|  Core 0 (FreeRTOS @ 15 Hz)               Core 1 (OV2640 Camera Loop)        |
|  - ST VL53L5CX 8x8 ToF LiDAR             - 8-bit DVP Parallel Bus (DMA)     |
|  - Dedicated I2C Port 0 (GPIO 21 / 47)   - Dedicated SCCB Port 1 (GPIO 4/5) |
|  - Filters valid targets (30-3500 mm)    - Buffers JPEG in 8 MB Octal PSRAM |
|  - Updates `g_closest_dist_mm`           - Assembles 6-byte atomic header   |
+--------------------------------------+--------------------------------------+
                                       |
         USB-C OTG Cable (921,600 baud | Phone supplies 5V power to board)
         Packet: [4B uint32 LE JPEG len][2B uint16 LE dist_mm][Raw JPEG]
                                       |
                                       v
+-----------------------------------------------------------------------------+
|                  ANDROID COMPANION APP (STANDALONE ON PHONE)                |
|                                                                             |
|  - USB OTG Ring Buffer (`UsbStreamService`) / Phone Camera (`YUV420`)       |
|  - Native Kotlin ONNX Runtime (`1.31.1`) -> `yolov8n.onnx` / `yolo26n.onnx` |
|  - Bounding Box HUD + Primary Obstacle Distance Association                 |
|  - Proximity Alerts: Safe (>100 cm) | Caution (50-100 cm) | Danger (<50 cm) |
|  - Tactile Haptic Feedback + Hardware Simulator for Testing Without Board   |
+-----------------------------------------------------------------------------+
```

---

## Current Capabilities vs. Roadmap

### Implemented Today (Wired System Baseline)
* **Dual-Core ESP32-S3 Firmware (`v2.1.0-RELEASE`):** Non-blocking FreeRTOS architecture isolating 400 kHz ToF LiDAR polling (Core 0) from DMA camera streaming (Core 1) over Native USB CDC at `921,600 baud`.
* **Standalone Android App (`v1.0.0-alpha`):** Powered directly over USB-C OTG with no PC required at runtime.
* **On-Device Dual YOLO Inference:** Switch dynamically between **YOLOv8 Nano** and **YOLO26 Nano** (`320x320` ONNX Runtime, 80 COCO classes including `person`, `chair`, `bench`, `dining table`, `car`, `bottle`, etc.).
* **Three App Input Sources:**
  * `ESP32-S3 Stream (Wired OTG)` for full camera + LiDAR fusion.
  * `Phone Inbuilt Camera` for standalone YOLO benchmarking without external hardware.
  * `Virtual Hardware Simulator` with a `15-300 cm` slider and Auto-Walk simulation so teammates without hardware can verify alert thresholds and haptics.
* **PC Diagnostic Suite (`PC-test/`):** Python OpenCV + PyTorch HUD and an 8x8 VL53L5CX LiDAR depth heatmap visualizer.

### Next Development Phase (Tracked on `dev`)
1. **End-User Interface & Profile Setup ([#5](https://github.com/amith-exe/Sensory-Pin/issues/5)):** Clean **Navigation** and **Deaf-Blind** user profiles with TalkBack accessibility, moving existing YOLO/Simulator tools into **Developer Mode**.
2. **Phone Call Attending & Tactile Switches ([#3](https://github.com/amith-exe/Sensory-Pin/issues/3), [#11](https://github.com/amith-exe/Sensory-Pin/issues/11)):** Distinct call-ring vibration cadences and physical ESP32 buttons to answer, reject, or end calls without touching the screen.
3. **Silent Map Navigation via Vibration ([#4](https://github.com/amith-exe/Sensory-Pin/issues/4)):** Read turn-by-turn Google Maps notifications and translate turns into Left / Center / Right vibration pulses with zero audio disturbance.
4. **Multimodal Gemini Room Description ([#6](https://github.com/amith-exe/Sensory-Pin/issues/6)):** Capture live frames on demand to summarize room layout, doors, and hazards via Gemini API.
5. **Wearable 3D Enclosure in Blender ([#7](https://github.com/amith-exe/Sensory-Pin/issues/7)):** Ergonomic chest-pin shell (`.blend` + `.stl`) with unobstructed 45-degree LiDAR optical clearance and tactile button caps.

*(Wireless Wi-Fi/ESP-NOW migration and AAC quick-phrase boards are intentionally deferred until the full wired system is proven end-to-end.)*

---

## Hardware Wiring (Freenove ESP32-S3 WROOM N16R8)

| Peripheral / Sensor Pin | ESP32-S3 Pin | Function / Bus |
|---|---|---|
| **VL53L5CX SDA** | **GPIO 21** | I2C Data Line (`Wire` Port 0, 400 kHz) |
| **VL53L5CX SCL** | **GPIO 47** | I2C Clock Line (`Wire` Port 0, 400 kHz) |
| **VL53L5CX VCC / GND** | **3V3 / GND** | 3.3V Regulated Power & Common Ground |
| **Status LED** | **GPIO 2** | Proximity Alert & Frame Heartbeat |
| **OV2640 Camera Bus** | **GPIO 4–18** | DVP 8-bit Data (`Y2–Y9`), `XCLK`, `PCLK`, `VSYNC`, `HREF`, SCCB (`I2C Port 1`) |
| **Octal OPI PSRAM** | **GPIO 35–37** | Internal 8 MB PSRAM for Camera Frame Buffers (Reserved) |

---

## Repository Structure

```text
Sensory-Pin/
├── .github/
│   └── CODEOWNERS                     # Repository owner review rules
├── .gitignore                         # Ignores compiled binaries (*.onnx, *.pt, *.apk, .pio/, build/)
├── AGENTS.md                          # Mandatory rules for AI coding agents & workflow invariants
├── LICENSE.md                         # MIT License
├── README.md                          # Project overview & quick start
├── requirements.txt                   # PC Python dependencies
│
├── docs/                              # Technical documentation & team guides
│   ├── TEAM_CONTEXT.md                # Teammate onboarding, local ONNX export & key-files map
│   ├── NEXT_PHASE_PLAN.md             # App/hardware UX flows & next-phase specs
│   ├── MODEL_DETECTION_CLASSES.md     # Full COCO-80 class list & ONNX tensor specifications
│   ├── HARDWARE_ARCHITECTURE_GUIDE.md # Deep-dive on SRAM/PSRAM, DMA, I2C, USB & wireless roadmap
│   ├── hardware_setup_guide.md        # Arduino IDE & ESP32-S3 wiring/setup guide
│   ├── PLATFORMIO_USER_GUIDE.md       # Step-by-step PlatformIO build & flashing manual
│   └── PROJECT_DOCUMENTATION.md       # System architecture & Dual-Core synchronization notes
│
├── Hardware/
│   ├── pinouts/                       # Board pinout reference diagram
│   ├── datasheets/                    # ST VL53L5CX datasheet & user manual PDFs
│   └── Firmware/                      # PlatformIO firmware workspace (requires owner approval to edit)
│       ├── platformio.ini             # PlatformIO environment & profile switcher
│       ├── dual_camera_lidar/         # [PRODUCTION v2.1.0] Dual-Core Camera + LiDAR streamer
│       └── tests/                     # Calibration sketches (`lidar_test`, `camera_stream`, `v1_test_wired`)
│
├── mobile_app/                        # Flutter Android app (v1.0.0-alpha) + Kotlin ONNX Runtime bridge
│   ├── android/                       # Kotlin `YoloOnnxEngine.kt`, `MainActivity.kt`, USB & R8 ProGuard config
│   ├── assets/labels/                 # `coco_labels.txt` (80 classes)
│   ├── lib/                           # Controllers, models, services (USB/Camera/YOLO/Haptics) & UI
│   ├── packages/usb_serial/           # Vendored Gradle 8/9 compatible USB serial plugin
│   └── pubspec.yaml
│
└── PC-test/                           # Desktop Python vision & 8x8 LiDAR diagnostic scripts
    ├── yolo8-code.py                  # PC YOLOv8 assistive HUD
    ├── yolo26-code.py                 # PC YOLO26 listener
    ├── lidar_visualizer.py            # 8x8 ToF LiDAR heatmap GUI
    ├── test_lidar_cli.py              # Terminal 8x8 matrix monitor
    └── test_sensor.py                 # Serial stream test monitor
```

---

## Quick Start

### 1. Mobile App (Android / Flutter)

Because `.onnx` weights are excluded by `.gitignore`, export both `320x320` ONNX models once before building the APK:

```powershell
pip install -r requirements.txt
pip install onnx onnxslim onnxruntime

python -c "from ultralytics import YOLO; YOLO('yolov8n.pt').export(format='onnx', imgsz=320, opset=17); YOLO('yolo26n.pt').export(format='onnx', imgsz=320, opset=17)"

New-Item -ItemType Directory -Force "mobile_app\assets\models" | Out-Null
Move-Item yolov8n.onnx mobile_app\assets\models\yolov8n.onnx -Force
Move-Item yolo26n.onnx mobile_app\assets\models\yolo26n.onnx -Force
```

Then analyze, test, and build the Android APK:

```powershell
cd mobile_app
flutter pub get
flutter analyze
flutter test

# Build smaller arm64-only APK for modern phones (or omit flag for universal APK):
flutter build apk --split-per-abi
```

Connect your Android phone over USB-C OTG to the ESP32-S3 (or choose **Phone Inbuilt Camera** / **Virtual Hardware Simulator** to test without hardware).

### 2. ESP32-S3 Firmware (PlatformIO)

```powershell
cd "Hardware\Firmware"
pio run --target upload
```

After flashing completes, press the physical **`RST`** button on the ESP32-S3 once to start streaming.

### 3. PC Diagnostic Tools

```powershell
pip install -r requirements.txt
python "PC-test\yolo8-code.py"          # Camera + YOLO + LiDAR HUD ('f' fullscreen, 'q' quit)
python "PC-test\lidar_visualizer.py"    # Standalone 8x8 LiDAR GUI (with tests/lidar_test firmware)
```

---

## Contributing & Branch Workflow

This repository uses a strict **3-tier branch flow**:

```text
  [feature / fix / docs branch]  --(Pull Request)-->  [dev]  --(Owner PR after testing)-->  [main]
```

* **Teammates & AI Agents:** Always branch off `dev` (`git checkout -b feat/<task> origin/dev`), verify changes locally, and open a Pull Request into **`dev`**. Never push directly to `dev` or `main`.
* **Firmware Rule:** Never edit files under `Hardware/Firmware/` without explicit permission from the repository owner (`@amith-exe`).
* Read [`AGENTS.md`](AGENTS.md) and [`docs/TEAM_CONTEXT.md`](docs/TEAM_CONTEXT.md) before starting development.

---

## Technical Documentation Index

* **[Team Context & Onboarding](docs/TEAM_CONTEXT.md)** — Fresh-clone setup, hardware-free testing, and AI agent key-files map.
* **[AI Agent Rules](AGENTS.md)** — Branch protection, firmware lock policy, wire protocol invariants, and commit status format.
* **[Next Phase Plan & User Flows](docs/NEXT_PHASE_PLAN.md)** — User UI vs Developer Mode, call handling, silent map vibration, Gemini room description, and hardware switch state matrix.
* **[Supported Object Detection Classes](docs/MODEL_DETECTION_CLASSES.md)** — Full list of 80 COCO (*Common Objects in Context*) classes supported by `YOLOv8n` & `YOLO26n`, plus ONNX tensor specs.
* **[Hardware Architecture Guide](docs/HARDWARE_ARCHITECTURE_GUIDE.md)** — Pinout isolation, SRAM/PSRAM memory design, OV2640 DVP DMA, VL53L5CX I2C firmware upload, and future wireless roadmap.
* **[Hardware Setup Guide](docs/hardware_setup_guide.md)** & **[PlatformIO User Guide](docs/PLATFORMIO_USER_GUIDE.md)** — Board wiring, flashing, and calibration instructions.
* **[Mobile App README](mobile_app/README.md)** — Flutter app architecture, USB-OTG setup, and simulator usage.

---

## License

This project is licensed under the MIT License — see [LICENSE.md](LICENSE.md) for details.
   
