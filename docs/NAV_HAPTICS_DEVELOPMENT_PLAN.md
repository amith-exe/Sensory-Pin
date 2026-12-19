# Silent Maps Navigation → Directional Haptics: Development Plan (Developer State)

> **Status:** `PLANNED — AWAITING PROCEED APPROVAL`  
> **Target Branch:** `dev`  
> **Scope:** Mobile App (`mobile_app/`, Android + Flutter) in **Developer State** — **no new pages/routes**, **zero paid Maps API keys**, and **no firmware edits** to `Hardware/Firmware/**`.

---

## 1. Objective

Capture live turn-by-turn walking navigation instructions **silently in the background** from the phone's installed Maps app (e.g., Google Maps muted/alerts-only, OsmAnd, Organic Maps) and convert them into distinct directional haptic cues:

* **`LEFT`**
* **`RIGHT`**
* **`STRAIGHT`**
* **`ARRIVED`**

Cues actuate the **phone's vibrator** immediately and dispatch a ready-to-wire **ESP32-S3 motor command hook** over USB-OTG when connected, avoiding speaker disturbance in public.

---

## 2. Guardrails & Project Invariants

1. **Zero New Pages / Routes:**
   * Keep the existing two screens only: `HomeScreen` and `PerceptionHudScreen`.
   * All developer toggles, live parsed Maps cue previews, and manual directional triggers live inside existing UI (`SimulatorControlPanel`, an inline card on `HomeScreen`, and a compact HUD pill on `PerceptionHudScreen`).
2. **Zero Paid Maps API Keys:**
   * Uses Android's built-in `NotificationListenerService` to read live ongoing navigation notifications posted by Google Maps / OsmAnd / Organic Maps.
   * Works even when Maps voice output is muted.
3. **Firmware Protection ([`AGENTS.md`](../AGENTS.md)):**
   * `Hardware/Firmware/**` is **not modified** in this phase.
   * `UsbStreamService` exposes an opt-in TX command method (`sendNavCueCommand`) and logs formatted commands (`NAV:L\n`, `NAV:R\n`, `NAV:S\n`, `NAV:A\n`) in developer state so the mobile pipeline is testable before ESP32-S3 motor firmware is added with owner approval.
4. **Android SDK Compatibility:**
   * `minSdk >= 24` (`mobile_app/android/app/build.gradle.kts`).
   * Native vibrator waveforms use `VibrationEffect.createWaveform` on API 26+ with `Vibrator.vibrate(long[], -1)` fallback on API 24–25.
5. **LiDAR Safety Priority:**
   * Critical obstacle proximity (`AlertLevel.danger`, `< 50 cm`) always takes priority over navigation cues so collision warnings are never masked.

---

## 3. System Data Flow

```text
[Phone Maps App (Muted / Alerts Only)]
   │  Posts live turn-by-turn notification
   ▼
[NavNotificationListenerService.kt]  (Android Background NotificationListenerService)
   │  Filters navigation packages + extracts title/text/bigText/subText
   │  Streams via EventChannel: com.sensorypin.sensory_pin_app/nav_events
   ▼
[NavNotificationService (Dart)]
   │
   ▼
[NavCueParser (Dart)] ──► NavCue(direction, distanceText, distanceMeters, rawText)
   │
   ▼
[PerceptionController]
   ├── Deduplication & distance-approach re-cue check
   ├── Safety priority check vs LiDAR AlertLevel.danger (< 50 cm)
   ├──► [HapticService] ──► [DirectionalHapticEngine.kt] ──► Phone Vibrator Waveform
   └──► [UsbStreamService.sendNavCueCommand] ──────────────► ESP32-S3 Motor TX Hook
```

---

## 4. Directional Tactile Cue Specification

| Cue | Meaning | Default Phone Vibration Pattern (ms) | ESP32-S3 TX Hook |
|---|---|---|---|
| **`LEFT`** | Turn / keep / slight / sharp left, U-turn | 2 short taps: `[0, 110, 85, 110]` | `NAV:L\n` |
| **`RIGHT`** | Turn / keep / slight / sharp right | 1 sustained pulse: `[0, 320]` | `NAV:R\n` |
| **`STRAIGHT`** | Continue / go straight / head along path | 1 brief tick: `[0, 85]` | `NAV:S\n` |
| **`ARRIVED`** | Destination reached / arrived | 3-beat cadence: `[0, 140, 80, 140, 80, 320]` | `NAV:A\n` |

### Parsing & Deduplication Rules (`NavCueParser`)
* **Priority order of keyword matching:**
  1. **`ARRIVED`:** `"arrived"`, `"you have reached"`, `"destination is on"`, `"at destination"`
  2. **`LEFT`:** `"turn left"`, `"keep left"`, `"slight left"`, `"sharp left"`, `"bear left"`, `"head left"`, `"u-turn"`
  3. **`RIGHT`:** `"turn right"`, `"keep right"`, `"slight right"`, `"sharp right"`, `"bear right"`, `"head right"`
  4. **`STRAIGHT`:** `"continue"`, `"go straight"`, `"keep straight"`, `"walk straight"`, `"head north/south/east/west"`, `"follow "`
* **Spam Suppression:** Ignore Maps timer/ETA-only updates that keep the same maneuver & road unless:
  * The direction changes, **or**
  * Distance crosses an approach threshold (e.g., `<= 25 m` before turn) after cooldown.

---

## 5. Phased Development Breakdown

### Phase 1 — Android Native Background Capture & Waveform Haptics
* **Files:**
  * Modify `mobile_app/android/app/src/main/AndroidManifest.xml` (register `NavNotificationListenerService` with `BIND_NOTIFICATION_LISTENER_SERVICE`).
  * Create `mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/NavNotificationListenerService.kt`.
  * Create `mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/DirectionalHapticEngine.kt`.
  * Modify `mobile_app/android/app/src/main/kotlin/com/sensorypin/sensory_pin_app/MainActivity.kt` to expose:
    * `MethodChannel("com.sensorypin.sensory_pin_app/nav")` (`isNotificationAccessGranted`, `openNotificationAccessSettings`, `getLatestNavNotification`)
    * `EventChannel("com.sensorypin.sensory_pin_app/nav_events")`
    * `MethodChannel("com.sensorypin.sensory_pin_app/haptics")` (`triggerPattern`)
* **Deliverable:** Background Maps notification capture + distinct hardware vibration waveforms on Android API 24+.

### Phase 2 — Dart Models, Parser, Arbitration & USB TX Hook
* **Files:**
  * Modify `mobile_app/lib/models/app_config.dart` (`NavDirection` enum).
  * Create `mobile_app/lib/models/nav_cue.dart` (`NavCue` data class).
  * Create `mobile_app/lib/services/nav_cue_parser.dart` (pure Dart parser + unit-testable distance extractor).
  * Create `mobile_app/lib/services/nav_notification_service.dart` (streams live notifications + developer injection helper).
  * Modify `mobile_app/lib/services/haptic_service.dart` (native directional triggers + LiDAR `danger` priority arbitration + cooldown).
  * Modify `mobile_app/lib/services/usb_stream_service.dart` (`sendNavCueCommand` opt-in USB TX hook + packet preview string).
  * Modify `mobile_app/lib/controllers/perception_controller.dart` (wires nav listener, parser, haptics, USB TX hook, and developer triggers).
* **Deliverable:** Complete background-to-haptic pipeline with zero hardware dependencies during development.

### Phase 3 — Developer-State UI Integration (Existing Pages Only)
* **Files (Zero New Pages):**
  * Modify `mobile_app/lib/ui/screens/home_screen.dart`:
    * Add compact inline **Silent Maps Nav Haptics (Dev)** card with enable toggle and **Grant Notification Access** button (opens Android System Settings directly).
  * Modify `mobile_app/lib/ui/widgets/simulator_control_panel.dart`:
    * Add **Developer Nav-Haptic Lab** section with:
      * Live parsed cue + raw Maps text + ESP32 TX packet preview (`NAV:*`)
      * One-tap cue buttons: **`LEFT`**, **`RIGHT`**, **`STRAIGHT`**, **`ARRIVED`**
      * Sample Maps instruction presets (e.g., `"Turn left onto MG Road (35 m)"`, `"Turn right in 20 m"`, `"Continue straight 120 m"`, `"You have arrived"`)
  * Modify `mobile_app/lib/ui/screens/perception_hud_screen.dart`:
    * Display a compact directional cue pill in the existing HUD overlay when a navigation cue is active/simulated.
* **Deliverable:** Full interactive testing on emulator and physical phone without adding any extra app pages.

### Phase 4 — Verification & Testing
1. **Dart Unit & Widget Tests:**
   * `mobile_app/test/nav_cue_parser_test.dart` (Google Maps, OsmAnd, Organic Maps strings, non-nav noise filtering, distance parsing).
   * `mobile_app/test/widget_test.dart` (existing `HomeScreen` + inline dev card + simulator triggers).
   * Commands:
     ```powershell
     & "$env:USERPROFILE\Flutter\flutter\bin\flutter.bat" analyze
     $env:NO_PROXY="127.0.0.1,localhost"; & "$env:USERPROFILE\Flutter\flutter\bin\flutter.bat" test
     ```
2. **Android Emulator (`emulator-5554`):**
   * Verify `Notification Access` settings intent opens cleanly and status updates upon return.
   * Verify `LEFT` / `RIGHT` / `STRAIGHT` / `ARRIVED` developer buttons and sample notification injection update HUD badge + ESP32 TX log.
3. **Physical Android Phone (`app-arm64-v8a-release.apk`):**
   * Verify real tactile differentiation across all 4 patterns with Google Maps muted/alerts-only during a live walking route.

---

## 6. Open Decisions Before Implementation

1. **Vibration patterns:** Confirm whether the 4 default patterns in Section 4 feel right for initial testing.
2. **ESP32-S3 command format:** Confirm ASCII (`NAV:L\n`, `NAV:R\n`, `NAV:S\n`, `NAV:A\n`) vs binary framing for future firmware sync.
3. **Developer panel visibility:** Confirm whether the **Developer Nav-Haptic Lab** in `SimulatorControlPanel` should appear only in `Virtual Hardware Simulator` mode or also be toggleable during `Phone Inbuilt Camera` / `ESP32-S3` testing.
