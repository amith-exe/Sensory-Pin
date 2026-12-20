# AGENTS.md — AI Coding Agent & Contributor Rules for Sensory-Pin

This file defines mandatory rules, architectural invariants, and workflow standards for any AI agent or contributor working in the **Sensory-Pin** repository.

---

## 1. Branch & Ownership Policy (STRICT 3-TIER FLOW)

```text
  [feature/fix/docs branch]  ──(Pull Request)──▶  [dev]  ──(Owner PR after testing)──▶  [main]
```

* **Feature / Task Branches (`feat/...`, `fix/...`, `docs/...`):**
  * **Teammates & AI agents MUST create a new branch off `dev`** for every task/issue (e.g., `git checkout -b feat/issue-5-user-ui dev`).
  * Push your feature branch (`git push -u origin feat/...`) and **open a Pull Request into `dev`** (`gh pr create --base dev`).
* **Integration Branch (`dev`):**
  * **NEVER push directly to `dev`** — changes land on `dev` via Pull Requests from feature branches.
* **Protected Production Branch (`main`):**
  * `main` is strictly reserved for the **repository owner (`@amith-exe`)**.
  * Code is promoted from `dev` → `main` via PR **only** after real hardware/device testing proves it works and the owner approves.
  * **NEVER push directly to `main`** unless the repository owner explicitly instructs you to do so.

---

## 2. Firmware Protection Rule (CRITICAL)

* **NEVER modify any firmware files without explicit user permission.**
  * Protected path: `Hardware/Firmware/**` (including `dual_camera_lidar/dual_camera_lidar.ino`, `platformio.ini`, and `Hardware/Firmware/tests/**`).
  * Always **ask the user and wait for explicit approval** before creating, editing, or flashing firmware code.
* **Special Commit Requirement for Approved Firmware Changes:**
  * Whenever the user explicitly approves a firmware edit, commit it in its own **dedicated firmware commit** (separate from mobile app or docs edits).
  * Use the commit prefix `firmware(<scope>): <short summary>` and include a detailed technical commit body documenting:
    1. Exact files modified and why
    2. GPIO / I2C / DVP / PSRAM / baud-rate or packet protocol changes
    3. Firmware version impact (currently `v2.1.0-RELEASE`)
    4. Compilation & physical board test status (`pio run` / hardware test)

---

## 3. Backend & Supabase Local-First Rule (CRITICAL)

* **Local-First Development & Testing ONLY (MANDATORY):**
  * All backend work (PostgreSQL schemas, SQL migrations, Row-Level Security policies, Edge Functions, Auth wiring, and Flutter data repositories) **MUST be developed, validated, and tested locally first** (via local migration/schema files, local Supabase CLI/Docker if available, local offline/mock fallback tests, and `flutter test`).
* **NEVER Modify Cloud Supabase Without Explicit User Confirmation:**
  * **Do NOT** run any cloud-mutating Supabase actions without **explicit user approval** after local verification passes.
  * Restricted cloud actions include (`supabase_mcp` or remote Supabase CLI):
    * Creating/pausing/restoring projects or branches (`create_project`, `create_branch`, `merge_branch`, etc.)
    * Applying migrations or mutating SQL (`apply_migration`, `INSERT`/`UPDATE`/`DELETE`/`DDL` via `execute_sql`, `supabase db push`)
    * Modifying Auth settings, Google OAuth providers, RLS policies, Storage buckets, or deploying Edge Functions (`deploy_edge_function`, `create_edge_function_secret`)
  * **Promotion Flow:** Verify locally -> present the SQL/migration diff and local test results to the user -> wait for explicit confirmation -> only then apply the approved changes to cloud Supabase.
* **Secret & Credential Hygiene:**
  * Never commit `.env` files, Supabase `service_role` keys, DB passwords, or OAuth secrets to git. Commit only sanitized `.env.example` templates.

---

## 4. Agent Git Commit & Status Reporting Rule (MANDATORY)

Whenever an AI agent makes changes in this repository, the agent **MUST** record a structured status summary in its git commit message detailing what happened:

```text
<type>(<scope>): <concise summary>

Status: <COMPLETE | PARTIAL | BLOCKED>
Changes:
- <file/module>: <what changed and why>
Verification:
- <exact command/test run and observed result, or "Not tested on hardware yet">
Next / Blockers:
- <remaining work or none>
```

Keep commits clean and never leave unrequested debug changes or untracked cache directories (`.pio/`, `build/`, `.gradle/`, `*.apk`, `*.onnx`, `*.pt`).

---

## 5. Current Project Phase & Architecture Scope

* **Active Phase:** **Wired USB-OTG End-to-End System** (`ESP32-S3 <-> Android Phone` over USB-C OTG).
* **Deferred Phase:** Wireless migration (Wi-Fi TCP/WebSocket, ESP-NOW, LiPo power) is documented in [`docs/HARDWARE_ARCHITECTURE_GUIDE.md`](docs/HARDWARE_ARCHITECTURE_GUIDE.md) and **out of scope** unless explicitly requested.

### Repository Layout
* `Hardware/Firmware/` — PlatformIO project (`dual_camera_lidar/` is active production `v2.1.0-RELEASE`; `tests/` holds calibration sketches).
* `Hardware/pinouts/` & `Hardware/datasheets/` — Freenove ESP32-S3 WROOM pinout diagram and VL53L5CX PDFs.
* `mobile_app/` — Flutter Android app (`v1.0.0-alpha`), native Kotlin ONNX bridge (`YoloOnnxEngine.kt`, `MainActivity.kt`), and vendored `packages/usb_serial/`.
* `PC-test/` — Python OpenCV + PyTorch YOLO & 8×8 LiDAR diagnostic tools.
* `docs/` — Project documentation, setup guides, team context, and COCO-80 model class reference.

---

## 6. Hardware, Protocol & ML Invariants (DO NOT BREAK)

1. **GPIO Isolation (Freenove ESP32-S3 WROOM N16R8):**
   * OV2640 Camera uses `GPIO 4–18` (`DVP` + `SCCB` on `I2C Port 1`).
   * ST VL53L5CX LiDAR uses `I2C Port 0` on **`GPIO 21` (SDA)** and **`GPIO 47` (SCL)** @ `400 kHz`.
   * Status LED is **`GPIO 2`**. Never move LiDAR onto camera pins `4–18`.
2. **Wired Serial Protocol (`921,600 baud`):**
   * Native USB CDC requires **`DTR = true`** (and `RTS` configured cleanly) for the ESP32-S3 to stream.
   * Binary packet frame:
     `[4-byte uint32 LE JPEG length] [2-byte uint16 LE closest distance mm] [Raw JPEG bytes]`
   * Any change to this header (e.g., adding 64-zone 8×8 depth data) requires coordinated updates across `dual_camera_lidar.ino` *(with permission)*, [`mobile_app/lib/services/usb_stream_service.dart`](mobile_app/lib/services/usb_stream_service.dart), and `PC-test/`.
3. **Mobile ML & Inference Contract (`mobile_app/`):**
   * Bundled runtime: `com.microsoft.onnxruntime:onnxruntime-android:1.31.1` (`minSdk >= 24` in [`mobile_app/android/app/build.gradle.kts`](mobile_app/android/app/build.gradle.kts)).
   * Supported models (`mobile_app/assets/models/`): `yolov8n.onnx` and `yolo26n.onnx`.
   * Tensor contract in [`YoloOnnxEngine.kt`](mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/YoloOnnxEngine.kt):
     * Input: `[1, 3, 320, 320]` float32 RGB normalized `[0.0–1.0]` with aspect-preserving letterboxing.
     * Output: `[1, 84, 2100]` (`[cx, cy, w, h]` + 80 COCO class scores, `confThreshold = 0.40`, `iouThreshold = 0.45`).
     * *(Note: If exporting `yolo26n` with `end2end=True`, its shape changes to `[1, 300, 6]`; keep `end2end=False` / `[1, 84, 2100]` unless `YoloOnnxEngine.kt` is explicitly updated.)*
   * **ProGuard / R8 Rule:** Keep [`mobile_app/android/app/proguard-rules.pro`](mobile_app/android/app/proguard-rules.pro) intact (`-keep class ai.onnxruntime.** { *; }`). Stripping ONNX Runtime classes causes release builds to crash with `JNI DETECTED ERROR: java_class == null` in `OrtSession.run`.
   * **Vendored USB Plugin:** `usb_serial` is vendored in `mobile_app/packages/usb_serial/` with `jcenter()` removed and JitPack configured in [`mobile_app/android/build.gradle.kts`](mobile_app/android/build.gradle.kts). Do not revert to pub.dev `usb_serial: ^0.5.2`.
   * **No Fake Detections in Real Camera/USB Modes:** [`YoloService`](mobile_app/lib/services/yolo_service.dart) must return real ONNX outputs (`[]` when empty) for `InputSource.phoneCamera` and `InputSource.esp32Usb`. Simulated detections (`generateSimulatorFallbackDetections`) are allowed **only** in `InputSource.simulator` when no device camera is available.
   * **HUD Alignment:** Keep `BoundingBoxPainter` inside `CameraPreview(..., child: ...)` (for phone camera) and inside `AspectRatio(4 / 3)` (for ESP32-S3 JPEG) so boxes match frame dimensions accurately.

---

## 7. Verification Checklist Before Committing

* **Mobile App (`mobile_app/`):**
  ```powershell
  & "C:\flutter\bin\flutter.bat" analyze
  $env:NO_PROXY="127.0.0.1,localhost"; & "C:\flutter\bin\flutter.bat" test
  ```
  *Note: Export `yolov8n.onnx` and `yolo26n.onnx` into `mobile_app/assets/models/` locally before running `flutter build apk` (models are `.gitignore`d).*
* **Firmware (`Hardware/Firmware/`, only when user approved firmware edits):**
  ```powershell
  pio run -d "Hardware\Firmware"
  ```
* **Git on Windows:** If `git push` fails with `schannel: SEC_E_UNTRUSTED_ROOT`, use:
  ```powershell
  git -c http.sslBackend=openssl push -u origin <your-feature-branch>
  ```
