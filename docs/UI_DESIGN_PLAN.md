# Sensory-Pin Mobile App: Complete UI/UX Design Plan

**Tracking Issue:** `#5` (`[UI/UX] Build End-User Assistive Interface, Profile Setup & Move Engineering HUD into Developer Mode`)  
**Branch:** `feat/issue-5-ui-design` (targets `dev`)  
**Scope:** Planning & UI specification only (paired with `docs/NEXT_PHASE_PLAN.md`; integrates with `#3` Calls, `#4` Map Navigation, `#6` Gemini Room Describe, and `#11` Hardware Switches).  
**Firmware Rule (`AGENTS.md`):** Zero changes to `Hardware/Firmware/**`.

---

## 1. Design Philosophy & Accessibility Standards

Sensory-Pin serves two completely different audiences inside one APK:
1. **End Users (Blind, Deaf-Blind & Visually Impaired Wearers):** Need oversized touch targets, predictable layout order, zero visual noise, TalkBack semantics, and audio-optional vibration-first feedback.
2. **Developers & Evaluators (Engineering Team):** Need live YOLO bounding boxes (`YOLOv8n` vs `YOLO26n`), raw USB/Camera FPS telemetry, and the Virtual Hardware Simulator.

### Color Tokens (Consistent with `mobile_app/lib/ui/theme/app_theme.dart`)

| Token | Hex | Role in User & Developer UI |
|---|---|---|
| `background` | `#090D16` | Primary dark scaffold background (reduces glare, maximizes contrast) |
| `surface` | `#131926` | Cards, status banners, settings tiles |
| `surfaceLight` | `#1E2638` | Highlighted/selected cards and borders |
| `primaryCyan` | `#00E5FF` | Primary actions, active navigation highlights, `DEV` indicator |
| `accentNeon` | `#00FFCC` | Secondary status accents |
| `alertSafe` | `#00FF66` | Clear path (`> 100 cm`), granted permissions, USB connected |
| `alertCaution` | `#FFB800` | Caution obstacle (`50–100 cm`), Deaf-Blind silent indicator, pending permission |
| `alertDanger` | `#FF3366` | Critical proximity (`< 50 cm`), Stop button, SOS trigger |
| `callAccent` | `#A855F7` | Incoming/Active Call override banner (distinct from obstacle colors) |

### Accessibility Rules (Mandatory on Every End-User Screen)
* **Touch Targets:** Minimum `48 x 48 dp` for secondary controls; **`64–76 dp` height** for primary session controls (`START ASSISTIVE SESSION`, `DESCRIBE ROOM`, `ANSWER`, `REJECT`, `STOP`).
* **TalkBack / Screen Readers:** Wrap interactive cards and dynamic status banners in Flutter `Semantics(...)` (`button: true`, `selected: ...`, `liveRegion: true` on safety zone transitions, incoming calls, and Gemini descriptions).
* **Font Scaling Safety:** Wrap scrollable content in `SingleChildScrollView` and avoid fixed-height text containers so Android `1.3x–2.0x` system font scaling never clips labels.
* **Deaf-Blind Zero-Audio Guarantee:** When `AssistiveProfile.deafBlind` is active, disable all TTS voice output automatically and rely strictly on distinct haptic waveforms + high-contrast visual cards.

---

## 2. Navigation Graph & Screen Hierarchy

```text
+-----------------------------------------------------------------------------+
|                            SensoryPinApp (main.dart)                        |
|                     Boot Route -> UserHomeScreen (Default)                  |
+--------------------------------------+--------------------------------------+
                                       |
      +--------------------------------+--------------------------------+
      |                                |                                |
      v                                v                                v
+-----------------------+    +---------------------+    +-----------------------+
| ProfileSettingsScreen |    | AssistiveSession    |    | DeveloperHomeScreen   |
| (Gear Icon / First    |    | Screen              |    | (Existing HomeScreen) |
|  Run Profile Setup)   |    | (START SESSION CTA) |    | (Top-bar "DEV" Toggle)|
+-----------------------+    +----------+----------+    +-----------+-----------+
                                        |                           |
                             Shows Priority Cards:                  v
                             - Obstacle Safety Bar      +-----------------------+
                             - Map Turn Banner (#4)     | PerceptionHudScreen   |
                             - Call Override (#3)       | (Existing YOLO HUD +  |
                             - Gemini Room Card (#6)    |  Virtual Switch Bar)  |
                                                        +-----------------------+
```

---

## 3. Screen-by-Screen UI Blueprint

### Screen 1: `UserHomeScreen` (New Default Landing Screen)

Replaces the engineering screen as the default entry view. Clean, scannable, and free of model-architecture jargon.

```text
+--------------------------------------------------+
| [SENSORY-PIN]  [USB: STANDBY]   [DEV]  [Settings]|
+--------------------------------------------------+
| ACTIVE ASSISTIVE PROFILE                         |
| +----------------------+ +---------------------+ |
| | * Navigation Mode    | |   Deaf-Blind Mode   | |
| | Vibration + Opt TTS  | | 100% Silent Haptics | |
| +----------------------+ +---------------------+ |
|                                                  |
| SYSTEM READINESS                                 |
| +----------------------------------------------+ |
| | ESP32-S3 USB-OTG Link       [Not Connected]  | |
| | Tap to test or connect via USB-C OTG cable   | |
| +----------------------------------------------+ |
| +----------------------------------------------+ |
| | Map Vibration Sync (#4)     [Needs Access ->]| |
| | Converts Google Maps turns to L/C/R pulses   | |
| +----------------------------------------------+ |
| +----------------------------------------------+ |
| | Phone Call Guard (#3)       [Ready]          | |
| | Alerts on ring; answer via pin switches      | |
| +----------------------------------------------+ |
| +----------------------------------------------+ |
| | Gemini Room AI (#6)         [Key Set]        | |
| | On-demand room & doorway spatial summary     | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |         START ASSISTIVE SESSION              | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

**Interactive Behavior:**
* **`USB` Status Pill:** Shows `USB: READY` (green) when ESP32-S3 is detected, `PHONE CAM` (cyan) if user enabled camera fallback in settings, or `USB: STANDBY` (amber).
* **Profile Cards:** Tapping either card persists `activeProfile` immediately and sends a quick confirmation pulse (`MODE:NAV` / `MODE:DEAFBLIND` when ESP32 is attached).
* **Readiness Cards:** Each card is tappable—tapping a card with `[Needs Access ->]` or `[Set Key ->]` jumps straight to the relevant permission prompt or `ProfileSettingsScreen` section.
* **`DEV` Top-Bar Button:** Single tap switches directly to `DeveloperHomeScreen` (with a crisp transition badge so evaluators know they entered Developer Mode).

---

### Screen 2: `ProfileSettingsScreen` (Profile Setup & Preferences)

Accessible via the Settings gear icon on `UserHomeScreen` (or an optional subtle `"Complete Profile Setup"` banner on first launch until `hasCompletedOnboarding == true`).

```text
+--------------------------------------------------+
| <-  Profile & Preferences                        |
+--------------------------------------------------+
| 1. DEFAULT ASSISTIVE PROFILE                     |
| ( ) Navigation Mode (Haptics + Optional TTS)     |
| (*) Deaf-Blind Mode (100% Silent Vibration Only) |
|                                                  |
| 2. PROXIMITY & FEEDBACK                          |
| Danger Alert Threshold:  [ 50 cm ]  <---o------> |
| Caution Alert Threshold: [100 cm ]  <-----o----> |
| Vibration Feedback:                 [ ON / OFF ] |
| Spoken Voice Guidance (Nav Mode):   [ ON / OFF ] |
| Voice Speech Rate:       [ 1.0x ]   <----o-----> |
|                                                  |
| 3. CALL & SAFETY CONTACTS                        |
| Caregiver / SOS Phone Number:                    |
| [ +91 XXXXX XXXXX                              ] |
|                                                  |
| 4. GEMINI ROOM AI (#6)                           |
| Gemini API Key (Stored Locally):                 |
| [ ••••••••••••••••••••••••••••   (Eye) ] [Test]  |
|                                                  |
| 5. ANDROID PERMISSIONS                           |
| - Camera Access                  [Granted]       |
| - Phone State & Answer Calls     [Grant ->]      |
| - Maps Notification Access       [Grant ->]      |
|                                                  |
| +----------------------------------------------+ |
| |               SAVE PROFILE                   | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

---

### Screen 3: `AssistiveSessionScreen` (Active End-User Session)

Runs during live use. **Zero bounding-box overlays, zero FPS badges, zero clutter.** All critical alerts use huge text (`24–48 sp`) and full-width touch regions.

#### A. Normal Navigation / Deaf-Blind Active State
```text
+--------------------------------------------------+
| <-  [DEAF-BLIND MODE]            [USB: STREAMING]|
+--------------------------------------------------+
| +----------------------------------------------+ |
| |  OBSTACLE STATUS: CAUTION OBSTACLE           | |
| |  74.0 cm   (Front Center)                    | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |  MAP NAVIGATION (#4)       [Test L / R]      | |
| |  <-  TURN LEFT IN 40 m                       | |
| |  (2 crisp left pulses sent)                  | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |  GEMINI ROOM DESCRIPTION (#6)     [Replay]   | |
| |  "Open doorway 1.5m ahead slightly left;     | |
| |   wooden chair 75cm to your right."          | |
| +----------------------------------------------+ |
|                                                  |
| Last Pin Switch Event: BTN_ACTION (Tap)          |
|                                                  |
| +----------------------------------------------+ |
| |        DESCRIBE ROOM (GEMINI AI)             | |
| +----------------------------------------------+ |
| +----------------------------------------------+ |
| |              STOP SESSION                    | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

#### B. Incoming Call Priority Override State (`#3`)
When Android emits a `RINGING` phone state, the middle area expands a high-contrast `#A855F7` Call Banner and triggers the rhythmic call-ring vibration cadence (pausing obstacle pulses while ringing):
```text
+--------------------------------------------------+
| +----------------------------------------------+ |
| |  INCOMING CALL                               | |
| |  "Caregiver / +91 98XXX XXXXX"               | |
| |                                              | |
| |  [  ANSWER CALL   ]   [  REJECT CALL   ]     | |
| |  (Switch 1: Tap)      (Switch 2: Tap)        | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```
When answered (`OFFHOOK`), the banner shrinks to an Active Call strip with a single giant **`END CALL`** button (`Switch 2 Tap` or `Switch 1 Long Press`).

#### C. Session Fallback Video Source Handling
* If **ESP32-S3 USB** is plugged in: streams live ESP32-S3 OV2640 + VL53L5CX telemetry automatically (kept invisible behind the clean UI unless user enters `DEV` mode, while frames stay ready for Gemini snapshots and safety alerts!).
* If ESP32-S3 is **not** attached: offers a subtle `"No USB Pin Connected — Using Phone Camera / Standby"` notice so the wearer can still use Phone Camera + Gemini Room Describe + Maps Vibration + Call Attending without hardware!

---

### Screen 4 & 5: Developer Mode (`DeveloperHomeScreen` & `PerceptionHudScreen`)

Preserves our existing engineering tools (`mobile_app/lib/ui/screens/home_screen.dart` and `perception_hud_screen.dart`) intact behind the **`DEV`** toggle:
* Top bar displays a clear **`DEVELOPER MODE`** pill and **`Back to User Mode`** button.
* Keeps:
  * **Model Selector:** `YOLOv8 Nano` vs `YOLO26 Nano`.
  * **Source Selector:** `ESP32-S3 Stream (Wired USB-OTG)`, `Phone Inbuilt Camera`, `Virtual Hardware Simulator`.
  * **Live Perception HUD:** Aspect-matched `BoundingBoxPainter`, FPS counter, `DistanceIndicator`, camera flip, haptic toggle, `SimulatorControlPanel`.
* **New Developer Tool Addition (Virtual Pin Switch Bar):**
  * Compact 3-button test strip in Simulator / Developer tools:
    * `[BTN1: Action]` (simulates `GPIO 1` tap / long-press -> Gemini Describe or Answer Call)
    * `[BTN2: Mode]` (simulates `GPIO 14` tap -> Cycle Profile or Reject/End Call)
    * `[BTN3: Nav/SOS]` (simulates `GPIO 41` tap / 2s hold -> Re-pulse Turn or SOS)
  * Also adds quick **Map Turn Sim Buttons** (`[L]`, `[C]`, `[R]`, `[Done]`) and **Simulate Incoming Call** button so teammates can QA all workflows without a second phone or ESP32 hardware.

---

## 4. State & Profile Data Model Plan

### `AssistiveProfile` & `UserProfileConfig` (in `lib/models/app_config.dart`)
```dart
enum AssistiveProfile {
  navigation, // Vibration + Map Turns + Optional TTS Audio
  deafBlind,  // 100% Silent Vibration-Only + High-Contrast Text Cards
}

class UserProfileConfig {
  final AssistiveProfile activeProfile;
  final double dangerThresholdCm;   // default: 50.0
  final double cautionThresholdCm;  // default: 100.0
  final bool hapticsEnabled;        // default: true
  final bool ttsEnabled;            // default: true (ignored in deafBlind mode)
  final double ttsSpeechRate;       // default: 0.50 (Android TTS scale)
  final String caregiverPhone;      // default: ''
  final String geminiApiKey;        // default: '' (stored locally only)
  final bool hasCompletedSetup;     // default: false
}
```

### Persistence Strategy
* Store `UserProfileConfig` locally as JSON (`profile_config.json` in Android app files directory via a minimal `MethodChannel` helper in `MainActivity.kt` or `shared_preferences`, avoiding extra heavy dependencies and keeping `flutter pub get --offline` clean).

### Reactive Integration Hooks in `PerceptionController`
Extend `PerceptionController` cleanly without breaking existing `HomeScreen` / `PerceptionHudScreen` getters:
* `UserProfileConfig profile` + `updateProfile(...)`
* `CallStatus callStatus` (`idle`, `ringing`, `active`) + `answerIncomingCall()`, `rejectOrEndCall()`
* `NavCue? activeNavCue` + `simulateNavCue(NavDirection)` + `triggerTestVibration(NavDirection)`
* `GeminiDescribeState` (`isLoading`, `lastDescription`, `error`) + `describeCurrentScene()`
* `handleHardwareSwitchEvent(HardwareSwitchEvent event)` (dispatched by both `UsbStreamService` and Developer Virtual Switch buttons!)

---

## 5. Planned File Changes (`mobile_app/`)

| File | Action | Purpose |
|---|---|---|
| `lib/models/app_config.dart` | Update | Add `AssistiveProfile`, `UserProfileConfig`, `NavDirection`, `CallStatus` |
| `lib/services/profile_storage_service.dart` | New | Local JSON save/load for `UserProfileConfig` |
| `lib/controllers/perception_controller.dart` | Update | Profile state, switch router, placeholders/hooks for Call/Maps/Gemini |
| `lib/ui/theme/app_theme.dart` | Update | Add `callAccent` token and accessible text/button styles |
| `lib/ui/screens/user_home_screen.dart` | New | Default end-user dashboard + `DEV` toggle |
| `lib/ui/screens/profile_settings_screen.dart` | New | Profile setup & preferences screen |
| `lib/ui/screens/assistive_session_screen.dart` | New | Active end-user session screen (Obstacle, Maps, Call, Gemini) |
| `lib/ui/screens/home_screen.dart` | Update | Label as **Developer Mode** + add exit button back to User UI |
| `lib/ui/widgets/virtual_switch_bar.dart` | New | Virtual ESP32 switch & call/map test triggers for Simulator/Dev mode |
| `lib/main.dart` | Update | Boot to `UserHomeScreen` |
| `test/widget_test.dart` | Update | Smoke tests covering `UserHomeScreen`, `ProfileSettingsScreen`, and switching into `DEV` mode |

---

## 6. Phased Implementation Plan (After Design Review)

1. **Step 1 — State & Persistence Foundation (`#5`):** Add `UserProfileConfig`, `ProfileStorageService`, and profile/virtual-switch methods on `PerceptionController`.
2. **Step 2 — User Home, Profile Setup & Developer Route (`#5`):** Build `UserHomeScreen` and `ProfileSettingsScreen`, wire `DEV` toggle to existing `HomeScreen` / `PerceptionHudScreen`, and switch `main.dart` root to `UserHomeScreen`.
3. **Step 3 — Active Assistive Session UI (`#5`):** Build `AssistiveSessionScreen` with live obstacle safety banner, Map Turn placeholder/live banner, Call Priority Override banner, Gemini Scene card, and `VirtualSwitchBar`.
4. **Step 4 — Wire Feature Services (`#3`, `#4`, `#6`):** Plug Android `CallManagerPlugin`, `MapNavListenerService`, and `GeminiVisionService` + TTS into the ready UI slots.
5. **Step 5 — Accessibility & Verification:** Run `flutter analyze`, `flutter test`, TalkBack navigation check on Galaxy A54 5G, and build `--split-per-abi` APK for review before merging `dev` -> `main`.
