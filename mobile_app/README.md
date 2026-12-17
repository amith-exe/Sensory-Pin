# Sensory-Pin Mobile App (v1.0.0-alpha)

The official Flutter Android companion application for the **Sensory-Pin** wearable assistive navigation system.

Streams synchronized **OV2640 camera frames** and **STMicroelectronics VL53L5CX Time-of-Flight (ToF) LiDAR depth telemetry** from a **Freenove ESP32-S3 WROOM** over high-speed wired USB-OTG (`921,600 baud`), running real-time on-device **ONNX Runtime YOLO object detection** (**YOLOv8 Nano** or **YOLO26 Nano**) and color-coded proximity haptic alerts without requiring a PC or internet connection at runtime.

---

## Features

1. **Wired High-Throughput USB-OTG Connection:**
   - Communicates directly with the ESP32-S3 Native USB CDC controller over USB-C OTG cable at **921,600 baud** (`DTR = true`, phone powers ESP32-S3 + LiDAR at 5V).
   - Decodes synchronized 6-byte binary headers via a ring buffer: `[4-byte frame length][2-byte LiDAR distance in mm][raw JPEG bytes]`.
2. **Real On-Device ONNX Runtime Inference (YOLOv8n & YOLO26n):**
   - Powered by native Kotlin `com.microsoft.onnxruntime:onnxruntime-android:1.31.1` via `YoloOnnxEngine.kt` (`[1, 3, 320, 320]` letterboxed RGB input -> `[1, 84, 2100]` output + class-aware NMS across 80 COCO classes).
   - Allows selecting **YOLOv8 Nano** or **YOLO26 Nano** at startup or switching live inside the HUD.
3. **Inbuilt Phone Camera Mode (`YUV_420_888` Live Stream):**
   - Streams live frames from the phone's camera directly through native YUV420 preprocessing and ONNX Runtime with orientation/mirroring alignment to benchmark YOLO without external ESP32 hardware.
4. **Assistive HUD with Spatial LiDAR Distance:**
   - Renders aspect-matched corner-bracket bounding boxes, class labels, confidence percentages, and live FPS.
   - Associates physical millimeter/centimeter LiDAR measurements with the primary obstacle in the user's central navigation path.
5. **Color-Coded Proximity Alerts & Haptic Actuation:**
   - **`[CLEAR / SAFE]`** ($> 100\text{ cm}$): Neon Green indicator.
   - **`[CAUTION]`** ($50\text{ cm} - 100\text{ cm}$): Amber indicator + medium haptic pulse.
   - **`[CRITICAL PROXIMITY]`** ($< 50\text{ cm}$): Rose Red indicator + heavy vibration alerts.
6. **Virtual Hardware Simulator & Test Mode:**
   - Built for teammates without physical ESP32-S3 hardware.
   - Provides a floating control panel with an interactive LiDAR slider (`15 cm` to `300 cm`), quick alert presets (`35cm DANGER`, `75cm CAUTION`, `200cm SAFE`), and **Auto-Walk Simulation** to test proximity transitions and haptics.

---

## Project Architecture

```text
mobile_app/
├── android/                         # Native Android Kotlin ONNX bridge, USB host & R8 ProGuard rules
│   └── app/
│       ├── build.gradle.kts         # minSdk >= 24, onnxruntime-android:1.31.1, ProGuard config
│       ├── proguard-rules.pro       # Keeps ai.onnxruntime.* and usb_serial JNI classes in release APKs
│       └── src/main/
│           ├── AndroidManifest.xml  # USB attached intent filters, camera & vibrate permissions
│           ├── res/xml/device_filter.xml # Supported USB VIDs (Espressif 0x303A, CH340, CP210x, FTDI)
│           └── kotlin/com/sensorypin/sensory_pin_app/
│               ├── MainActivity.kt      # Flutter MethodChannel (`com.sensorypin.sensory_pin_app/yolo`)
│               └── YoloOnnxEngine.kt    # Native YUV420/JPEG letterbox preprocessing, ONNX & NMS
│
├── assets/
│   ├── labels/coco_labels.txt       # 80 standard COCO classification labels
│   └── models/                      # Local .onnx weights (gitignored; export before APK build)
│
├── packages/
│   └── usb_serial/                  # Vendored Gradle 8/9 compatible usb_serial plugin (mavenCentral/JitPack)
│
├── lib/
│   ├── main.dart                    # App entry point, MultiProvider & dark theme initialization
│   ├── models/
│   │   ├── app_config.dart          # YoloModelType, InputSource, ConnectionStatus, AlertLevel
│   │   ├── stream_frame.dart        # Synchronized image bytes + LiDAR distance model
│   │   └── detection_result.dart    # Normalized bounding box geometry, labels & distance tags
│   ├── services/
│   │   ├── usb_stream_service.dart  # Low-latency USB serial ring buffer & 6-byte packet parser
│   │   ├── phone_camera_service.dart# YUV420 camera streaming, lens flipping & rotation math
│   │   ├── yolo_service.dart        # MethodChannel inference dispatcher & LiDAR obstacle binding
│   │   └── haptic_service.dart      # Tactile vibration cues for obstacle proximity
│   ├── controllers/
│   │   └── perception_controller.dart # Central reactive state manager (Provider)
│   └── ui/
│       ├── theme/app_theme.dart
│       ├── screens/
│       │   ├── home_screen.dart     # Model selector, source toggle & hardware launch
│       │   └── perception_hud_screen.dart # Aspect-matched video + bounding box HUD overlay
│       └── widgets/
│           ├── bounding_box_painter.dart
│           ├── distance_indicator.dart
│           └── simulator_control_panel.dart
│
├── pubspec.yaml
└── test/widget_test.dart
```

---

## How to Run

### Prerequisites
* Flutter SDK (installed at `C:\flutter`).
* Android smartphone running Android 7.0 (API 24) or newer with **USB-OTG** support.
* USB-C to USB-C data cable (or OTG adapter).
* **Developer Options** and **USB Debugging** enabled on the phone for ADB installation.

### 1. Export Local ONNX Models (Required Once After Cloning)
Large `.onnx` model files are excluded by `.gitignore`. From the repository root (`Sensory-Pin/`), generate both `320x320` models into `mobile_app/assets/models/`:

```powershell
pip install -r requirements.txt
pip install onnx onnxslim onnxruntime

python -c "from ultralytics import YOLO; YOLO('yolov8n.pt').export(format='onnx', imgsz=320, opset=17); YOLO('yolo26n.pt').export(format='onnx', imgsz=320, opset=17)"

New-Item -ItemType Directory -Force "mobile_app\assets\models" | Out-Null
Move-Item yolov8n.onnx mobile_app\assets\models\yolov8n.onnx -Force
Move-Item yolo26n.onnx mobile_app\assets\models\yolo26n.onnx -Force
```

### 2. Analyze, Test & Run
From `mobile_app/`:

```powershell
& "C:\flutter\bin\flutter.bat" pub get
& "C:\flutter\bin\flutter.bat" analyze
$env:NO_PROXY="127.0.0.1,localhost"; & "C:\flutter\bin\flutter.bat" test
& "C:\flutter\bin\flutter.bat" run --release
```

### 3. Build Installable Android APK

```powershell
# Smaller arm64-only APK (~68 MB, recommended for modern phones):
& "C:\flutter\bin\flutter.bat" build apk --split-per-abi

# Universal APK (~160 MB across arm64-v8a, armeabi-v7a, x86_64):
& "C:\flutter\bin\flutter.bat" build apk --release
```

APKs are output under `mobile_app/build/app/outputs/flutter-apk/`.

---

## Connecting to the ESP32-S3 Hardware

1. Flash the ESP32-S3 with the production dual-core firmware (`Hardware/Firmware/dual_camera_lidar`).
2. Plug one end of a USB-C data cable into the **USB / OTG** port of the ESP32-S3 board.
3. Plug the other end into your Android phone.
4. Tap **OK / Allow** when Android asks permission for **Sensory-Pin** to access the USB device.
5. Select **YOLOv8 Nano** or **YOLO26 Nano**, choose **ESP32-S3 Stream (Wired USB-OTG)**, and tap **START HARDWARE & PERCEPTION**.

---

## Testing Without Hardware (Camera & Simulator Modes)

1. **Phone Inbuilt Camera Mode:** Choose **Phone Inbuilt Camera** on the home screen to run live on-device ONNX YOLO detection on your phone's front/back camera (`0 objects` when pointing at an empty wall; bounding boxes track real COCO objects in view).
2. **Virtual Hardware Simulator Mode:** Choose **Virtual Hardware Simulator (No Hardware)**, expand the bottom **SIMULATOR** drawer, and test the `15–300 cm` distance slider, preset buttons (`35cm DANGER`, `75cm CAUTION`, `200cm SAFE`), and **Auto-Walk Simulation** with haptic alerts.
