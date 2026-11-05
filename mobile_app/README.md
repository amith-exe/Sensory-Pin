# Sensory-Pin Mobile App (v1.0.0-alpha)

The official Flutter mobile application for the **Sensory-Pin** wearable assistive navigation system.

Streams synchronized **OV2640 camera frames** and **STMicroelectronics VL53L5CX 8×8 multizone LiDAR depth telemetry** from a **Freenove ESP32-S3 WROOM** over high-speed wired USB-OTG (`921,600 baud`), performing real-time on-device **YOLO object detection** (**YOLOv8n** or **YOLO26n**) and multi-zone obstacle proximity alerts.

---

## 📱 Features

1. **Wired High-Throughput USB-OTG Connection:**
   - Communicates with the ESP32-S3 Native USB-Serial/JTAG controller over USB-C OTG cable at **921,600 baud**.
   - Decodes synchronized 6-byte binary headers: `[4-byte frame length][2-byte LiDAR distance in mm][raw JPEG bytes]`.
2. **Dual Model Selector (YOLOv8n vs YOLO26n):**
   - User has the option to select whether to run **YOLOv8n** (Ultralytics Nano - 80 COCO classes) or **YOLO26n** (Next-Gen architecture) from the initial setup screen or toggle dynamically on the fly.
3. **Inbuilt Phone Camera Fallback Mode:**
   - Seamlessly toggle between **ESP32-S3 USB Stream** and the **Phone's Inbuilt Camera** to benchmark and test YOLO model detections anywhere, even without physical hardware plugged in.
4. **Assistive HUD with Spatial LiDAR Distance:**
   - Renders bounding box corner brackets, class labels, and confidence percentages.
   - Automatically attaches physical millimeter/centimeter LiDAR measurements directly to the central obstacle in the user's travel path.
5. **Color-Coded Proximity Alerts & Haptic Actuation:**
   - **`[CLEAR / SAFE]`** ($> 100\text{ cm}$): Neon Green indicator.
   - **`[CAUTION]`** ($50\text{ cm} - 100\text{ cm}$): Amber indicator + gentle haptic pulse.
   - **`[CRITICAL PROXIMITY]`** ($< 50\text{ cm}$): Rose Red flashing indicator + urgent haptic vibration pulses for blind/visually-impaired users.
6. **Virtual Hardware Simulator & Test Mode (No Hardware Required!):**
   - Built specifically for team members or evaluators who do not possess physical hardware.
   - Includes an interactive floating control panel with an **interactive LiDAR distance slider** (`15 cm` to `300 cm`), quick alert test presets (`35 cm DANGER`, `75 cm CAUTION`, `200 cm SAFE`), and an automated **Auto-Walk Simulation** mode that smoothly oscillates distance to simulate walking toward obstacles and testing haptics!

---

## 📂 Project Architecture

```text
mobile_app/
├── android/                         # Native Android configuration (USB host & camera permissions)
│   └── app/src/main/
│       ├── AndroidManifest.xml      # USB attached intent filters & hardware features
│       └── res/xml/device_filter.xml# Supported USB VIDs (Espressif 0x303A, CH340, CP210x)
│
├── assets/
│   └── labels/
│       └── coco_labels.txt          # 80 standard COCO classification labels
│
├── lib/
│   ├── main.dart                    # App entry point, MultiProvider & theme initialization
│   │
│   ├── models/
│   │   ├── app_config.dart          # Enums (YoloModelType, InputSource, ConnectionStatus, AlertLevel)
│   │   ├── stream_frame.dart        # Synchronized image bytes + distance telemetry model
│   │   └── detection_result.dart    # Bounding box geometry, labels & distance tags
│   │
│   ├── services/
│   │   ├── usb_stream_service.dart  # Low-latency USB serial ring buffer & packet framing
│   │   ├── phone_camera_service.dart# Android camera controller & lens flipping
│   │   ├── yolo_service.dart        # YOLOv8n & YOLO26n pipeline & COCO post-processing
│   │   └── haptic_service.dart      # Tactile vibration cues for obstacle proximity
│   │
│   ├── controllers/
│   │   └── perception_controller.dart # Central reactive state manager (Provider)
│   │
│   └── ui/
│       ├── theme/
│       │   └── app_theme.dart       # Cyber-Assistive dark mode theme
│       ├── screens/
│       │   ├── home_screen.dart     # Model selector, source toggle & hardware connection
│       │   └── perception_hud_screen.dart # Live video HUD with bounding box overlays
│       └── widgets/
│           ├── bounding_box_painter.dart # CustomPainter rendering HUD brackets & tags
│           ├── distance_indicator.dart   # Real-time distance gauge in centimeters
│           └── simulator_control_panel.dart # Interactive virtual distance slider & auto-walk suite
│
├── pubspec.yaml                     # Dependencies (usb_serial, camera, provider)
└── test/
    └── widget_test.dart             # Unit & widget smoke tests
```

---

## 🚀 How to Run

### Prerequisites
* Flutter SDK (installed at `C:\flutter`).
* Android smartphone running Android 5.0 (API 21) or newer with **USB-OTG** support.
* USB-C to USB-C data cable (or USB-C to Micro-USB OTG adapter).
* Developer Mode and **USB Debugging** enabled on the Android device.

### 1. Connect Device
Connect your Android phone to your PC via USB cable. Verify it appears in the device list:
```powershell
& "C:\flutter\bin\flutter.bat" devices
```

### 2. Run the App
From the `mobile_app/` folder, run:
```powershell
& "C:\flutter\bin\flutter.bat" run
``` 

### 3. Build Release APK
To generate a standalone installable Android APK:
```powershell
& "C:\flutter\bin\flutter.bat" build apk --release
```
The resulting APK will be saved at:
`mobile_app/build/app/outputs/flutter-apk/app-release.apk`

---

## 🔌 Connecting to the ESP32-S3 Hardware

1. Flash the ESP32-S3 with the production dual-core firmware (`Hardware/Firmware/dual_camera_lidar`).
2. Plug one end of a USB-C data cable into the **USB / OTG** port of the ESP32-S3 board.
3. Plug the other end into your Android phone via a USB-C OTG connector.
4. If your phone asks for permission to open **Sensory-Pin** when the USB device is attached, tap **Allow / OK**.
5. In the app:
   - Choose your preferred model (**YOLOv8 Nano** or **YOLO26 Nano**).
   - Select **ESP32-S3 Stream (Wired USB-OTG)**.
   - Tap **START HARDWARE & PERCEPTION**.
6. The app will immediately begin streaming live camera frames and displaying the measured LiDAR distance with real-time bounding boxes!

---

## 🧪 Testing Without Hardware (Simulator & Demo Mode)

If you or your team members do **not** have the physical ESP32-S3 or VL53L5CX LiDAR hardware, you can test 100% of the app's features using the built-in **Virtual Hardware Simulator**:

1. Launch the app on your phone (or an Android emulator/desktop).
2. On the home screen:
   - Select your YOLO model (**YOLOv8 Nano** or **YOLO26 Nano**).
   - Under **Select Video & Depth Source**, choose **`Virtual Hardware Simulator (No Hardware)`**.
   - Tap **START HARDWARE & PERCEPTION**.
3. In the Perception HUD:
   - Tap the **SIMULATOR (Hardware Test Suite)** panel at the bottom to expand it.
   - **Test Distance Proximity Warnings:** Drag the slider from `15 cm` to `300 cm` to observe the HUD color transitions:
     - Drag to `< 50 cm`: The indicator turns **Flashing Rose Red (`CRITICAL PROXIMITY`)** and haptic vibration pulses actuate.
     - Drag to `50 - 100 cm`: The indicator turns **Amber (`CAUTION OBSTACLE`)**.
     - Drag to `> 100 cm`: The indicator turns **Neon Green (`CLEAR PATH`)**.
   - **Quick Presets:** Tap `[35cm DANGER]`, `[75cm CAUTION]`, or `[200cm SAFE]`.
   - **Auto-Walk Simulation:** Tap **Start Auto-Walk Simulation** to let the virtual agent walk toward obstacles and retreat automatically while observing dynamic bounding boxes and distance tags.
   - **Model Testing:** Tap the model pill in the top bar to switch between YOLOv8n and YOLO26n in real time.

