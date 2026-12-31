# Sensory-Pin Team Context & Onboarding Guide

Welcome to the **Sensory-Pin** development workspace! This guide gives every teammate full context on how the project works, how to set up your environment cleanly (with or without physical hardware), and our team Git workflow.

---

## 1. Team Git Workflow (Feature Branches → `dev` → `main`)

| Branch | Purpose | Who Updates It |
|---|---|---|
| **`feat/*`, `fix/*`, `docs/*`** | Individual teammate tasks & issues (branched off `dev`) | **Teammates & AI agents** (push here & open PR → `dev`) |
| **`dev`** | Shared integration & testing branch | **Pull Requests only** (no direct teammate pushes!) |
| **`main`** | Verified, working production releases | **Repo owner (`@amith-exe`) only** (merges `dev` → `main`) |

### Golden Team Rules
1. **Never push directly to `main` or `dev`:** Always branch off `dev` (`git checkout -b feat/issue-5-user-ui origin/dev`), push your branch, and open a **Pull Request into `dev`**.
2. **Never edit `Hardware/Firmware/` without explicit permission.** Ask the repo owner before changing `.ino` or `platformio.ini` files. Approved firmware edits must go in a dedicated commit detailing exact hardware/protocol changes.
3. **Never force-commit binaries:** `*.onnx`, `*.pt`, `*.apk`, `.pio/`, `build/`, and `.gradle/` are ignored by [`.gitignore`](../.gitignore).
4. **Descriptive commits:** State what changed, what was tested/verified (phone, simulator, or physical ESP32-S3), and any open issues.

---

## 2. Quick Setup for New Teammates (Fresh Clone)

### Step A: Clone `dev` and Create Your Feature Branch
```powershell
git clone -b dev https://github.com/amith-exe/Sensory-Pin.git
cd Sensory-Pin

# Create your own branch before making any edits (never commit directly to dev or main)
git checkout -b feat/<short-task-name>
```

*(When ready to submit your work: `git push -u origin feat/<short-task-name>` and open a Pull Request with base `dev` via GitHub or `gh pr create --base dev --fill`.)*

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

## 5. AI Agent Setup & Key Files Map (For Antigravity, Cursor, Codex, Claude)

If you use an AI coding agent on your laptop, giving it the right context files prevents broken pinouts, Gradle/ProGuard crashes, or accidental firmware/branch edits.

### Core Context Files AI Agents Read
| File | Role for AI Agents |
|---|---|
| [`AGENTS.md`](../AGENTS.md) | **Primary rulebook** (auto-loaded by Antigravity, Codex, Cursor). Defines `dev` vs `main`, firmware permission lock, commit status format, and ONNX/USB invariants. |
| [`docs/TEAM_CONTEXT.md`](TEAM_CONTEXT.md) | This onboarding guide, local `.onnx` regeneration steps, and active roadmap. |
| [`docs/MODEL_DETECTION_CLASSES.md`](MODEL_DETECTION_CLASSES.md) | Exact COCO-80 labels (`0–79`), `320x320` / `[1, 84, 2100]` tensor spec, and missing classes. |
| [`docs/HARDWARE_ARCHITECTURE_GUIDE.md`](HARDWARE_ARCHITECTURE_GUIDE.md) | Verified ESP32-S3 GPIO pinout, PSRAM/DVP/I2C architecture, and 6-byte USB packet spec. |
| [`docs/HARDWARE_UX_AND_WIRING_SPEC.md`](HARDWARE_UX_AND_WIRING_SPEC.md) | **Finalized hardware UX, exact GPIO wiring (`3` motors + `3` switches), MOSFET/NPN schematic & USB current budget.** |
| [`.github/CODEOWNERS`](../.github/CODEOWNERS) | Repository owner (`@amith-exe`). |

*(Tip for **Claude Code** or tools that look for `CLAUDE.md` instead of `AGENTS.md`: tell the agent `"Read AGENTS.md and docs/TEAM_CONTEXT.md first"` at the start of a session.)*

### Which Code Files Should Your Agent Read by Task?
Point your agent directly to these files so it edits cleanly without guessing:

* **Mobile UI, State & Simulator Mode:**
  * [`mobile_app/lib/controllers/perception_controller.dart`](../mobile_app/lib/controllers/perception_controller.dart) — Central `Provider` pipeline (`USB`, `PhoneCamera`, `Simulator`)
  * [`mobile_app/lib/models/app_config.dart`](../mobile_app/lib/models/app_config.dart) — Models, sources, alert distance thresholds (`< 50 cm`, `< 100 cm`)
  * [`mobile_app/lib/ui/screens/home_screen.dart`](../mobile_app/lib/ui/screens/home_screen.dart) & [`perception_hud_screen.dart`](../mobile_app/lib/ui/screens/perception_hud_screen.dart)
* **YOLO / ONNX Runtime & Phone Camera:**
  * [`mobile_app/lib/services/yolo_service.dart`](../mobile_app/lib/services/yolo_service.dart) — Flutter inference dispatcher & LiDAR obstacle binding
  * [`mobile_app/lib/services/phone_camera_service.dart`](../mobile_app/lib/services/phone_camera_service.dart) — `YUV_420_888` streaming & rotation math
  * [`mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/YoloOnnxEngine.kt`](../mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/YoloOnnxEngine.kt) & [`MainActivity.kt`](../mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/MainActivity.kt) — Native ONNX Runtime + NMS
  * [`mobile_app/android/app/proguard-rules.pro`](../mobile_app/android/app/proguard-rules.pro) — Critical R8 release JNI keep rules
  * [`mobile_app/assets/labels/coco_labels.txt`](../mobile_app/assets/labels/coco_labels.txt) — COCO-80 label map
* **USB-OTG Serial & Packet Framing:**
  * [`mobile_app/lib/services/usb_stream_service.dart`](../mobile_app/lib/services/usb_stream_service.dart) — `921,600` baud ring buffer & `[4B len][2B dist_mm][JPEG]` parser
  * [`mobile_app/lib/models/stream_frame.dart`](../mobile_app/lib/models/stream_frame.dart) — Frame data structure
  * [`mobile_app/android/app/src/main/res/xml/device_filter.xml`](../mobile_app/android/app/src/main/res/xml/device_filter.xml) — USB VID/PID filters (`0x303A`, `CH340`, `CP210x`, `FTDI`)
  * [`mobile_app/packages/usb_serial/`](../mobile_app/packages/usb_serial/) — Vendored Gradle 8/9 compatible USB serial plugin
* **Haptics, Alerts & HUD Rendering:**
  * [`mobile_app/lib/services/haptic_service.dart`](../mobile_app/lib/services/haptic_service.dart) — Tactile vibration alerts
  * [`mobile_app/lib/ui/widgets/distance_indicator.dart`](../mobile_app/lib/ui/widgets/distance_indicator.dart) & [`bounding_box_painter.dart`](../mobile_app/lib/ui/widgets/bounding_box_painter.dart)
* **Firmware & PC Diagnostics *(Read-Only unless owner approves firmware edits!)*:**
  * [`Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino`](../Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino) & [`platformio.ini`](../Hardware/Firmware/platformio.ini)
  * [`PC-test/yolo8-code.py`](../PC-test/yolo8-code.py) & [`PC-test/lidar_visualizer.py`](../PC-test/lidar_visualizer.py)

### Ready-to-Use Starter Prompt for Teammates
> *"Read `AGENTS.md` and `docs/TEAM_CONTEXT.md`. Create a new feature branch off `dev` (never push directly to `main` or `dev`, and never touch `Hardware/Firmware/` without asking first). Then help me implement `<your task>`, verify with `flutter analyze` and `flutter test`, commit with the required status format, and open a PR to `dev`."*

---

## 6. Essential Reading Map

| File | Topic |
|---|---|
| [`AGENTS.md`](../AGENTS.md) | Mandatory rules for AI coding agents & repository invariants |
| [`docs/NEXT_PHASE_PLAN.md`](NEXT_PHASE_PLAN.md) | Prioritized next-phase plan, App UI flow, Hardware Switch flow & Gemini/Maps specs |
| [`docs/MODEL_DETECTION_CLASSES.md`](MODEL_DETECTION_CLASSES.md) | All 80 supported COCO classes & model tensor specs |
| [`docs/HARDWARE_ARCHITECTURE_GUIDE.md`](HARDWARE_ARCHITECTURE_GUIDE.md) | Pinout, PSRAM, DMA, I2C buses, USB protocol & wireless roadmap |
| [`docs/HARDWARE_UX_AND_WIRING_SPEC.md`](HARDWARE_UX_AND_WIRING_SPEC.md) | Finalized scope matrix, 3-motor & 3-switch schematic, current budget & hardware UX |
| [`docs/hardware_setup_guide.md`](hardware_setup_guide.md) | Hardware wiring & setup guide |
| [`docs/PLATFORMIO_USER_GUIDE.md`](PLATFORMIO_USER_GUIDE.md) | Building & flashing ESP32-S3 firmware |
| [`mobile_app/README.md`](../mobile_app/README.md) | Flutter mobile app architecture & usage |
