# Multimodal Gemini Room & Scene

Technical documentation, implementation record, and testing guide for the **Gemini AI Visual Assistant** feature in **Sensory-Pin** (`mobile_app/`).

---

## 1. Project Overview

**Multimodal Gemini Room & Scene** adds on-demand multimodal scene understanding and voice question-answering to **Sensory-Pin** for blind, visually impaired, and deaf-blind users.

While the existing **Sensory-Pin** perception pipeline provides continuous real-time object bounding boxes (YOLOv8n / YOLO26n) and LiDAR proximity alerts (`< 50 cm` danger, `50–100 cm` caution, `> 100 cm` safe), YOLO is limited to 80 COCO object classes and cannot answer open-ended spatial questions such as *"Where is the door?"*, *"What objects are on the table?"*, or *"Describe what is in front of me."*

This feature complements—without replacing—the real-time pipeline by letting the user capture a single frame on demand, ask a spoken question via the phone microphone, send the image + question to **Google Gemini 2.5 Flash (`gemini-2.5-flash`)**, and receive a concise **1–2 sentence** spatial answer displayed on screen and optionally spoken aloud via Android Text-to-Speech (TTS).

---

## 2. Original Requirements

| Requirement | Summary |
|---|---|
| **HUD Entry Button** | Add a compact **`GEMINI`** button at the bottom of `PerceptionHudScreen`. |
| **Dedicated Assistant Screen** | Tapping **`GEMINI`** navigates to a dedicated `GeminiAssistantScreen`. |
| **On-Demand Image Capture** | Capture the latest available frame from the active camera source without continuous uploads or interrupting YOLO/LiDAR/USB. |
| **Manual & Voice Triggers** | Provide a **`DESCRIBE ROOM`** button for manual testing and an **`ASK (MIC)`** button for spoken questions. |
| **Spoken & Visual Responses** | Display concise 1–2 sentence spatial answers on screen and read them aloud in **Navigation Mode**. |
| **Deaf-Blind Mode** | Remain completely silent (no TTS), displaying text visually with a haptic confirmation cue. |
| **API Key Management** | Save the Gemini API key securely on device via `ProfileSettingsScreen` and validate it against `gemini-2.5-flash`. |
| **Inactivity Auto-Timeout** | Automatically stop listening/speaking and close the active session after a configurable inactivity period (default `30s`), plus a manual stop/exit button. |
| **Error Resilience** | Missing API key, offline network, HTTP `401`/`403`/`429` errors, and timeouts must show accessible messages without crashing. |

---

## 3. Existing Project Architecture

The mobile application (`mobile_app/`) uses `Provider` (`MultiProvider` in `mobile_app/lib/main.dart`) with a **Model → Service → Controller → UI** structure:

* **`PerceptionController` (`mobile_app/lib/controllers/perception_controller.dart`):**
  * Orchestrates `InputSource.esp32Usb`, `InputSource.phoneCamera`, and `InputSource.simulator`.
  * **`esp32Usb` pipeline (`UsbStreamService`):** Receives `921,600` baud USB-OTG serial packets (`[4B uint32 LE length][2B uint16 LE distance_mm][raw JPEG bytes]`) into `StreamFrame` (`latestFrame`) and runs `YoloService.detectFromJpeg(...)` + `HapticService.triggerAlert(...)`.
  * **`phoneCamera` pipeline (`PhoneCameraService`):** Streams `CameraImage` (`YUV_420_888`) frames to `_onCameraFrame(CameraImage)` and runs `YoloService.detectFromCameraImage(...)` via native `YoloOnnxEngine.kt` (`MethodChannel("com.sensorypin.sensory_pin_app/yolo")`).
  * **`simulator` pipeline:** Uses the phone camera if available or synthetic fallback detections, driven by a 15 Hz timer (`_simulatorTimer`) and `SimulatorControlPanel`.

**Non-Breaking Integration:**
All Gemini, settings, voice, and session-timeout logic lives in separate services, a separate `GeminiAssistantController`, and separate screens. `PerceptionController` continues running YOLO, USB serial, and LiDAR uninterrupted; it exposes a single additive `captureLatestJpeg()` method used only when the user requests a scene description or asks a question.

---

## 4. Implementation Details

### Modified Files

| File | Changes Made |
|---|---|
| `mobile_app/pubspec.yaml` | Added `http: ^1.3.0`, `flutter_secure_storage: ^9.2.4`, `shared_preferences: ^2.5.3`, `speech_to_text: ^7.0.0`, `flutter_tts: ^4.2.2`, and `image: ^4.5.3`. |
| `mobile_app/android/app/src/main/AndroidManifest.xml` | Added `INTERNET` and `RECORD_AUDIO` permissions, plus `<queries>` intents for `android.speech.RecognitionService` and `android.intent.action.TTS_SERVICE` (required on Android 11+). |
| `mobile_app/lib/main.dart` | Registered `ProfileSettingsService` (`..load()`) in `MultiProvider`. |
| `mobile_app/lib/controllers/perception_controller.dart` | Added `captureLatestJpeg()`, `_encodeCameraImageToJpeg()`, `_YuvSnapshotPayload`, and `_yuv420ToJpegIsolate()` (using `compute()`). |
| `mobile_app/lib/ui/screens/home_screen.dart` | Added a Settings `IconButton` in `AppBar.actions` to open `ProfileSettingsScreen`. |
| `mobile_app/lib/ui/screens/perception_hud_screen.dart` | Added the compact **`GEMINI`** `FloatingActionButton.small` in `_buildBottomControlBar` to navigate to `GeminiAssistantScreen`. |

### Newly Created Files

| File | Primary Classes / Responsibilities |
|---|---|
| `mobile_app/lib/services/profile_settings_service.dart` | `AssistantFeedbackMode`, `ProfileSettingsService` — encrypted Keystore storage for the Gemini API key (`flutter_secure_storage`), plus `shared_preferences` for feedback mode and inactivity timeout. |
| `mobile_app/lib/services/gemini_vision_service.dart` | `ApiKeyValidationResult`, `GeminiServiceException`, `GeminiVisionService` — REST client for `gemini-2.5-flash` validation and multimodal image+question requests. |
| `mobile_app/lib/services/voice_assistant_service.dart` | `VoiceAssistantService` — `SpeechToText` microphone capture and `FlutterTts` speech output (silenced when `silentMode: true`). |
| `mobile_app/lib/controllers/gemini_assistant_controller.dart` | `AssistantSessionState`, `GeminiAssistantController` — coordinates capture, Gemini inference, TTS/haptic output, manual stop, and 1-second tick inactivity countdown. |
| `mobile_app/lib/ui/screens/gemini_assistant_screen.dart` | `GeminiAssistantScreen` — status pill, mode badge, countdown, JPEG snapshot preview, question/response card, and action buttons. |
| `mobile_app/lib/ui/screens/profile_settings_screen.dart` | `ProfileSettingsScreen` — API key input/visibility toggle, **Save & Validate Key**, clear key, Navigation/Deaf-Blind mode selector, and timeout chips (`15s`, `30s`, `60s`, `Off`). |

### Navigation Flow

```text
HomeScreen
  ├── [AppBar Settings Icon] ──▶ ProfileSettingsScreen
  └── [START HARDWARE & PERCEPTION] ──▶ PerceptionHudScreen
                                            └── [Bottom "GEMINI" Button] ──▶ GeminiAssistantScreen
                                                                               └── [STOP & EXIT ASSISTANT] ──▶ PerceptionHudScreen
```

Because `PerceptionController` lives in the root `MultiProvider` and `GeminiAssistantScreen` is pushed via `Navigator.of(context).push(...)`, the underlying camera or USB stream stays active in the background and resumes immediately upon returning to `PerceptionHudScreen`.

### Camera Snapshot Processing

* **`InputSource.esp32Usb`:** `PerceptionController.captureLatestJpeg()` copies `latestFrame!.imageBytes` directly (already valid JPEG bytes from `UsbStreamService`).
* **`mobile_app/lib/controllers/perception_controller.dart` (`PhoneCameraService` / `phoneCamera`):** `captureLatestJpeg()` sets a `Completer<Uint8List?>` (`_jpegSnapshotCompleter`) with a 2-second timeout. On the next `_onCameraFrame(CameraImage)` callback, the Y/U/V plane bytes are copied synchronously before CameraX recycles the frame, then converted to an oriented JPEG inside a background `compute(_yuv420ToJpegIsolate, payload)` isolate. If the oriented snapshot's longest side exceeds `512px`, it is resized to `512px` and encoded at JPEG `quality: 70` (this affects only the on-demand Gemini snapshot; live camera preview and YOLO inference remain untouched).

---

## 5. Gemini API Details

* **Model:** `gemini-3.8-flash` *(migrated from `gemini-2.5-flash` on `2026-12-19` after encountering `HTTP 404` during API key validation)*
* **Endpoint:** `https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent`
* **Authentication Header:** `x-goog-api-key: <user-key>` (stored locally in Android Keystore via `flutter_secure_storage`; never hardcoded or committed).
* **System Instruction:**
  > *"You are Sensory-Pin, a concise visual assistant for a blind user. Describe the scene or answer the user's question in 1 to 2 clear, direct, spatial sentences using left, right, center, or ahead when helpful. Do not use markdown formatting, bullet points, or emojis."*
* **Request Payload:**
  * `system_instruction`: blind-assistant system prompt above.
  * `contents`: user question text (plus optional `(Optional LiDAR front distance reading: <cm> cm.)` when `latestDistanceMm > 0`) and `inline_data` (`mime_type: "image/jpeg"`, base64-encoded JPEG bytes).
  * `generationConfig`: `temperature: 0.3`, `maxOutputTokens: 256`, `thinkingConfig: {'thinkingLevel': 'LOW'}` (`45s` HTTP timeout in `analyzeImage()`).
* **Key Validation:** `GeminiVisionService.validateApiKey()` sends a minimal `POST` (`"Reply with OK."`, `maxOutputTokens: 8`) to `gemini-3.8-flash` and returns `ApiKeyValidationResult(isValid, message)`.
* **Error Handling:** `_mapHttpError()` parses Google's JSON `error.message` via `_extractErrorMessage()` and maps empty keys, missing frames, `SocketException` (offline), `TimeoutException`, HTTP `400`, `401`/`403`, `404`, `429`, and `5xx` into clear user-facing `GeminiServiceException` messages without exposing the API key.

---

## 6. User Interface

* **`PerceptionHudScreen` (`mobile_app/lib/ui/screens/perception_hud_screen.dart`):** Compact cyan **`GEMINI`** `FloatingActionButton.small` placed in `_buildBottomControlBar` beside the input-source switch and stop buttons.
* **`GeminiAssistantScreen` (`mobile_app/lib/ui/screens/gemini_assistant_screen.dart`):**
  * Top row: `AssistantSessionState` pill (`READY`, `LISTENING`, `CAPTURING`, `ANALYZING`, `SPEAKING`, `TIMED OUT`, `ERROR`), mode badge (`VOICE ON` / `SILENT`), and `Auto-off: <N>s` countdown.
  * Middle: Captured JPEG preview (`Image.memory`) and scrollable question/response card.
  * Bottom controls: **`DESCRIBE ROOM`**, **`ASK (MIC)`**, and **`STOP & EXIT ASSISTANT`**.
* **`ProfileSettingsScreen` (`mobile_app/lib/ui/screens/profile_settings_screen.dart`):** Obscured API key field, **SAVE & VALIDATE KEY**, clear-key button, **Navigation Mode** vs. **Deaf-Blind Mode** cards, and timeout selector chips (`15s`, `30s`, `60s`, `Off`).

---

## 7. Development and Verification History

### 2026-12-19 — Initial Implementation & Build Verification
1. **Read-Only Investigation:** Audited `AGENTS.md`, `docs/TEAM_CONTEXT.md`, `mobile_app/README.md`, `AndroidManifest.xml`, `PerceptionController`, `UsbStreamService`, `PhoneCameraService`, `HapticService`, and `HomeScreen`/`PerceptionHudScreen` before making any edits.
2. **Baseline Device Verification (Pre-Gemini):**
   * Verified baseline `app-debug.apk` (`272,440,170` bytes) on physical **Xiaomi `22021211RI`** (Android 14 / API 34) via ADB.
   * Confirmed clean launch (`APP_PID=15392`), Impeller OpenGLES initialization, 80 COCO label loading, native ONNX `yolov8n` loading (`true`), `CAMERA` runtime permission grant, and live Phone Inbuilt Camera operation.
3. **Implementation Stages Executed:**
   * Stage 1: Updated `pubspec.yaml` & `AndroidManifest.xml`; resolved dependencies via `flutter pub get`.
   * Stage 2: Created `ProfileSettingsService` and `GeminiVisionService`.
   * Stage 3: Added `captureLatestJpeg()` + YUV420→JPEG isolate to `PerceptionController`; created `VoiceAssistantService`.
   * Stage 4: Created `GeminiAssistantController`, `GeminiAssistantScreen`, and `ProfileSettingsScreen`; wired `main.dart`, `home_screen.dart`, and `perception_hud_screen.dart`.
   * Stage 5: Ran static analysis, unit/widget tests, and debug APK build.
4. **Post-Implementation Verification Results:**
   * `flutter analyze`: **0 errors, 0 warnings** (14 `info`-level notices, including `flutter/material.dart` deprecation hints on Flutter 3.50.3 and `prefer_initializing_formals` / `SpeechListenOptions` hints).
   * `flutter test`: **1/1 passed** (`SensoryPinApp boots successfully`).
   * `flutter build apk --debug --android-skip-build-dependency-validation`: **Succeeded** in `210.8s` (installed Android SDK Platform 35 and CMake 3.22.1 during Gradle build; `--android-skip-build-dependency-validation` bypassed Flutter 3.50.3's AGP `9.1.0` vs. `9.1.1` check without modifying `settings.gradle.kts`).
   * **Generated Debug APK:** `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` (`313,323,238` bytes).
5. **Physical Device Install & Startup (`2026-12-19`):**
   * Installed `app-debug.apk` onto **Xiaomi `22021211RI`** (`46dc3d09`, Android `14`) via `adb install -r` (`Success`, existing app data preserved).
   * Launched `com.sensorypin.sensory_pin_app/.MainActivity` (`APP_PID=8304`) with Impeller OpenGLES, 80 COCO labels, and `yolov8n` native ONNX loaded (`true`), zero startup crashes.
   * **Testing Blocker Found:** Setting up the API key returned `Gemini request failed (HTTP 404)` on `gemini-2.5-flash`.

### 2026-12-19 — Migration to `gemini-3.8-flash` & Error Parsing
1. **Reason for Migration:** `gemini-2.5-flash` returned `HTTP 404` during API key validation, and `_mapHttpError()` did not surface Google's JSON `error.message`.
2. **Files Changed:**
   * `mobile_app/lib/services/gemini_vision_service.dart` — Updated `_model` from `'gemini-2.5-flash'` to `'gemini-3.8-flash'`, updated `validateApiKey()` success message, and added `_extractErrorMessage()` in `_mapHttpError()` to parse Google's JSON `error.message` for `400`, `401`, `403`, `404`, and `429` without exposing the API key.
   * `mobile_app/lib/ui/screens/profile_settings_screen.dart` — Updated section header to `'GEMINI 3.8 FLASH API KEY'`.
3. **Verification Results:**
   * `flutter analyze`: **0 errors, 0 warnings** (14 `info`-level notices).
   * `flutter test`: **1/1 passed** (`SensoryPinApp boots successfully`).
   * `flutter build apk --debug --android-skip-build-dependency-validation`: **Succeeded** in `64.0s`.
4. **Device Install & Launch (`2026-12-19`):**
   * After freeing device storage, `adb install -r "mobile_app\build\app\outputs\flutter-apk\app-debug.apk"` (`339,182,415` bytes) succeeded (`Performing Streamed Install` → `Success`, existing app data preserved).
   * Launched `com.sensorypin.sensory_pin_app/.MainActivity` (`APP_PID=17373`) with zero startup crashes; API key validation succeeded, but `analyzeImage()` hit `TimeoutException` (`"Gemini took too long to respond. Please try again."`) at the `20s` limit.

### 2026-12-19 — Response-Speed Optimization (Timeout, Thinking Level & Snapshot Size)
1. **Issue Observed:** `analyzeImage()` timed out after `20s` when sending full-resolution `quality: 82` camera snapshots to `gemini-3.8-flash` with default thinking enabled.
2. **Files Changed:**
   * `mobile_app/lib/services/gemini_vision_service.dart` — Increased `analyzeImage()` timeout from `20s` to `45s`, set `thinkingConfig: {'thinkingLevel': 'LOW'}`, and set `maxOutputTokens: 256`.
   * `mobile_app/lib/controllers/perception_controller.dart` — Updated `_yuv420ToJpegIsolate()` to resize the Gemini snapshot to a maximum `512px` longest dimension (when larger) and encode at JPEG `quality: 70`, leaving live camera preview and YOLO inference unchanged.
3. **Verification Results:**
   * `flutter analyze`: **0 errors, 0 warnings** (14 `info`-level notices).
   * `flutter test`: **1/1 passed** (`SensoryPinApp boots successfully`).
   * `flutter build apk --debug --android-skip-build-dependency-validation`: **Succeeded** in `23.2s`.
4. **Remaining Limitations & Re-Test Status:**
   * Total latency still depends on mobile/Wi-Fi upload speed and cloud inference time.
   * Optimized `app-debug.apk` (`339,182,704` bytes) installed (`Success`) and launched on Xiaomi `22021211RI` (`APP_PID=23043`, zero crashes); manual **`DESCRIBE ROOM`** and **`ASK (MIC)`** re-test in progress.

---

## 8. Current Status

| Item | Status |
|---|---|
| Feature code (`GeminiVisionService`, `ProfileSettingsService`, `VoiceAssistantService`, `GeminiAssistantController`, UI screens, `PerceptionController.captureLatestJpeg`) | **Implemented** |
| `flutter pub get`, `flutter analyze` (0 errors/warnings), `flutter test` (1/1 passed), `app-debug.apk` build (`313,323,238` bytes) | **Build Verified** |
| End-to-end testing of Gemini UI, mic STT, TTS, Deaf-Blind mode, and API key validation on physical phone | **Not Yet Tested on Physical Phone** |
| End-to-end testing with physical ESP32-S3 OV2640 + VL53L5CX badge | **Not Yet Tested with ESP32 Badge Camera** |
| Physical badge switch (`BTN:ACTION` / Switch 2) trigger | **Planned / Not Implemented (Deferred)** |

---

## 9. Physical Testing Checklist

- [x] Install `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` onto the Android phone (`adb install -r ...`). *(Verified on Xiaomi `22021211RI`, Android 14, `APP_PID=8304`)*
- [ ] **API Key Validation:** Open Profile Settings, enter a valid Gemini API key, tap **SAVE & VALIDATE KEY**, and verify green confirmation; test an invalid key and offline state for accessible errors.
- [ ] **Camera Snapshot:** Start **Phone Inbuilt Camera**, tap **`GEMINI`**, and confirm the captured preview image matches the live camera orientation.
- [ ] **Describe Room:** Tap **`DESCRIBE ROOM`** and verify a concise 1–2 sentence spatial description appears.
- [ ] **Voice Question Recognition:** Tap **`ASK (MIC)`**, grant microphone permission, ask *"Where is the door?"* or *"Is there a chair in front of me?"*, and confirm speech-to-text transcription triggers Gemini.
- [ ] **Spoken Response (Navigation Mode):** Confirm Android TTS speaks the response aloud and resets the `30s` countdown after speaking completes.
- [ ] **Deaf-Blind Silent Mode:** Switch to **Deaf-Blind Mode** in Profile Settings, run **DESCRIBE ROOM**, and confirm zero audio output with haptic feedback + visual text.
- [ ] **Inactivity Timeout & Manual Stop:** Wait `30s` without interaction and verify state transitions to `TIMED OUT`; also verify **`STOP & EXIT ASSISTANT`** immediately halts listening/speaking and returns to `PerceptionHudScreen`.
- [ ] **Camera / YOLO Continuity:** Return to `PerceptionHudScreen` and confirm live camera preview and YOLO bounding boxes continue uninterrupted.
- [ ] **ESP32 USB Camera Compatibility:** Connect the ESP32-S3 via USB-OTG, select **ESP32-S3 Stream**, and confirm **`DESCRIBE ROOM`** captures `StreamFrame.imageBytes` and includes valid LiDAR distance context.

---

## 10. Future Improvements

* **Physical Switch Trigger (`BTN:ACTION`):** Coordinate with the repository owner to add a lightweight control/event packet in `Hardware/Firmware/` and `UsbStreamService._parseBuffer()`, then wire it directly to `GeminiAssistantController.describeRoom()` or `startVoiceQuestion()`.
* **Latency & Performance:** Cache or downscale high-resolution snapshots if needed, and keep YUV420→JPEG encoding isolated to on-demand requests.
* **Accessibility:** Add full `Semantics` labels, TalkBack announcements, and customizable TTS speech rate.
* **Production API Key Security:** For public release builds, move from user-supplied device keys to a backend proxy or Firebase App Check-protected gateway so API keys are never distributed in client binaries.

---

## 11. Git and Team Development Rules

Per `AGENTS.md` and `docs/TEAM_CONTEXT.md`:

* **Active Branch:** Work on **`dev`** (or a feature branch from `dev`).
* **Protected Branch:** Never push directly to **`main`** (reserved for `@amith-exe`).
* **Firmware Lock:** Never modify `Hardware/Firmware/` without explicit owner approval.
* **Working Tree Hygiene:** Preserve existing generated/lock-file changes (`pubspec.lock`, `generated_plugin_registrant.*`) unless intentionally updating dependencies; never commit `.apk`, `.onnx`, `.pt`, or API keys.
* **Commit & Push Policy:** Do not commit or push without explicit user authorization; follow the structured status commit format in `AGENTS.md` when committing.
