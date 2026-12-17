# Sensory-Pin Team Context & Onboarding Guide

Welcome to the **Sensory-Pin** development workspace! This guide gives every teammate full context on how the project works, how to set up your environment cleanly (with or without physical hardware), and our team Git workflow.

---

## 1. Team Git Workflow (`dev` vs `main`)

| Branch | Purpose | Who Pushes Here |
|---|---|---|
| **`dev`** | Active team development & integration | **All teammates & AI agents** |
| **`main`** | Verified, working production releases | **Repo owner (`@amith-exe`) only** |

### Golden Team Rules
1. **Always work on `dev`** (or a short-lived feature branch from `dev` merged back into `dev`). Never push experimental code straight to `main`.
2. **Never edit `Hardware/Firmware/` without explicit permission.** Ask the repo owner before changing `.ino` or `platformio.ini` files. Approved firmware edits must go in a dedicated commit detailing exact hardware/protocol changes.
3. **Never force-commit binaries:** `*.onnx`, `*.pt`, `*.apk`, `.pio/`, `build/`, and `.gradle/` are ignored by [`.gitignore`](../.gitignore).
4. **Descriptive commits:** State what changed, what was tested/verified (phone, simulator, or physical ESP32-S3), and any open issues.

---

## 2. Quick Setup for New Teammates (Fresh Clone)

### Step A: Clone the `dev` Branch
```powershell
git clone -b dev https://github.com/amith-exe/Sensory-Pin.git
cd Sensory-Pin
```

### Step B: Regenerate the ONNX Models (Required Before Building the Android APK!)
Because `.onnx` and `.pt` files are `.gitignore`d to keep GitHub fast, `mobile_app/assets/models/` is empty on a fresh clone. Generate both `320x320` ONNX models locally using Python:

```powershell
pip install -r requirements.txt
pip install onnx onnxslim onnxruntime

python -c "from ultralytics import YOLO; YOLO('yolov8n.pt').export(format='onnx', imgsz=320, opset=17); YOLO('yolo26n.pt').export(format='onnx', imgsz=320, opset=17)"

New-Item -ItemType Directory -Force "mobile_app\assets\models" | Out-Null
Move-Item yolov8n.onnx mobile_app\assets\models\yolov8n.onnx -Force
Move-Item yolo26n.onnx mobile_app\assets\models\yolo26n.onnx -Force
```

*(macOS/Linux teammates can run the same Python export and `mkdir -p mobile_app/assets/models && mv yolov8n.onnx yolo26n.onnx mobile_app/assets/models/`.)*

### Step C: Run or Build the Flutter Mobile App
```powershell
cd mobile_app
flutter pub get
flutter analyze
flutter test

# Build smaller arm64-only APK (~68 MB) for modern Android phones:
flutter build apk --split-per-abi
# Or install directly onto an attached Android phone via USB debugging:
flutter run --release
```

*(Windows-specific tip: If `flutter build apk` hits an `AccessDeniedException` on `merged_native_libs` due to OneDrive syncing, pause OneDrive or stop the Gradle daemon and clear `mobile_app\build\app\intermediates\merged_native_libs`.)*

---

## 3. Testing Without Physical ESP32-S3 Hardware

You do **not** need the ESP32-S3 or VL53L5CX LiDAR hardware to develop or test mobile features:

1. **Phone Inbuilt Camera Mode:**
   * Select **YOLOv8 Nano** or **YOLO26 Nano**, choose **Phone Inbuilt Camera**, and tap **START HARDWARE & PERCEPTION**.
   * Runs real on-device ONNX Runtime object detection against the live phone camera feed across 80 COCO classes (`person`, `chair`, `bench`, `dining table`, `bottle`, etc. — see [`MODEL_DETECTION_CLASSES.md`](MODEL_DETECTION_CLASSES.md)).
2. **Virtual Hardware Simulator Mode:**
   * Choose **Virtual Hardware Simulator (No Hardware)** to test the `15–300 cm` distance slider, `35cm DANGER` / `75cm CAUTION` / `200cm SAFE` presets, Auto-Walk oscillation, and haptic vibration triggers.

---

## 4. Current Project State & Active Wired Roadmap

### What Already Works (`v1.0.0-alpha` App + `v2.1.0` Firmware)
* Dual-core ESP32-S3 firmware streaming `480x320` OV2640 JPEG + VL53L5CX closest distance (`30–3500 mm`) at `921,600 baud` ([`dual_camera_lidar.ino`](../Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino)).
* Android app with real native ONNX Runtime inference (`YOLOv8n` & `YOLO26n`), USB-OTG serial receiver, phone camera mode, simulator mode, and R8 release ProGuard protection.

### Next Features to Build on `dev` (Wired Phase)
1. **End-to-End Wired ESP32-S3 <-> Android Testing:** Verify USB-OTG frame latency, add stream rotation toggle (`0°/90°/180°/270°`), and auto-reconnect.
2. **8×8 LiDAR Spatial Upgrade:** Expand wired USB packets *(with firmware owner approval)* to include all 64 ToF zones for **per-object distance matching**, **wall detection**, and **Left/Center/Right clearance**.
3. **Offline Voice Guidance (TTS) & Distance-Scaled Haptics:** Android `TextToSpeech` obstacle announcements + variable-rate vibration waveforms.
4. **Custom Door & Stairs Model:** Fine-tune and export a custom `320x320` ONNX model since `door`, `wall`, and `stairs` are not part of COCO-80.

---

## 5. Essential Reading Map

| File | Topic |
|---|---|
| [`AGENTS.md`](../AGENTS.md) | Mandatory rules for AI coding agents & repository invariants |
| [`docs/MODEL_DETECTION_CLASSES.md`](MODEL_DETECTION_CLASSES.md) | All 80 supported COCO classes & model tensor specs |
| [`docs/HARDWARE_ARCHITECTURE_GUIDE.md`](HARDWARE_ARCHITECTURE_GUIDE.md) | Pinout, PSRAM, DMA, I2C buses, USB protocol & wireless roadmap |
| [`docs/hardware_setup_guide.md`](hardware_setup_guide.md) | Hardware wiring & setup guide |
| [`docs/PLATFORMIO_USER_GUIDE.md`](PLATFORMIO_USER_GUIDE.md) | Building & flashing ESP32-S3 firmware |
| [`mobile_app/README.md`](../mobile_app/README.md) | Flutter mobile app architecture & usage |
