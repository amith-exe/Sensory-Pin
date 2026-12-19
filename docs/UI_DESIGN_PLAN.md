# Sensory-Pin Mobile App: Complete UI/UX Design Plan (Caretaker & User Roles)

**Tracking Issue:** `#5` (`[UI/UX] Build End-User Assistive Interface, Profile Setup & Move Engineering HUD into Developer Mode`)  
**Branch:** `docs/ui-caretaker-user-plan` (targets `dev`)  
**Scope:** Updated planning & UI specification only (paired with `docs/NEXT_PHASE_PLAN.md`; integrates `#3` Calls, `#4` Map Navigation, `#6` Gemini Room Describe, and `#11` Hardware Switches).  
**Firmware Rule (`AGENTS.md`):** Zero changes to `Hardware/Firmware/**`.

---

## 1. Core Role Split: Why Caretaker + User Mode?

Because the end user has limited visual or touchscreen accessibility (blind / deaf-blind), they should **not** be asked to configure thresholds, grant Android system permissions, or paste API keys.

Sensory-Pin splits the app into **three clear experiences**:

1. **Caretaker Mode (Full Setup & Monitoring):**
   * Caretaker signs up / logs in with their **Gmail** account and creates/assigns a **User Profile** during onboarding.
   * Caretaker fills in all user details (mode, thresholds, emergency contact, Gemini key, Android permissions) and can monitor wearable connection & safety status.
2. **User Accessibility Mode (Locked-Down, Simplified Wearer Screen):**
   * Caretaker (or assisted setup) signs the wearer's device into **Accessibility Mode** using the **same Caretaker Gmail**.
   * Automatically pulls the Caretaker-assigned profile and locks configuration screens behind a **Caretaker Unlock (Long Press + PIN / Gmail)** so the wearer can never accidentally misconfigure or break settings.
   * Shows only clear wearable status (**Connected / Disconnected**), assigned mode, and oversized tactile controls for live **Obstacle Alerts**, **Silent Map Navigation (`#4`)**, **Phone Call Attending (`#3`)**, **Gemini Room Describe (`#6`)**, and **Caretaker SOS**.
3. **Developer Mode (`DEV` Toggle):**
   * Preserves all engineering/testing tools unchanged (**YOLOv8n / YOLO26n**, **ESP32 USB / Phone Camera / Virtual Simulator**, bounding boxes, FPS, Virtual Pin Switch Bar).

---

## 2. Design Tokens & Accessibility Standards

### Color Tokens (from `mobile_app/lib/ui/theme/app_theme.dart`)

| Token | Hex | Role in Caretaker, User & Developer UI |
|---|---|---|
| `background` | `#090D16` | Primary dark scaffold background (glare-free, maximum contrast) |
| `surface` | `#131926` | Cards, status panels, form surfaces |
| `surfaceLight` | `#1E2638` | Active/selected cards and borders |
| `primaryCyan` | `#00E5FF` | Primary actions, Caretaker highlights, `DEV` indicator |
| `accentNeon` | `#00FFCC` | Secondary status accents |
| `alertSafe` | `#00FF66` | Clear path (`> 100 cm`), Wearable Connected, permissions granted |
| `alertCaution` | `#FFB800` | Caution obstacle (`50–100 cm`), Deaf-Blind silent mode, pending setup |
| `alertDanger` | `#FF3366` | Critical proximity (`< 50 cm`), Disconnected alert, SOS, Stop |
| `callAccent` | `#A855F7` | Incoming / Active Call override banner |

### Accessibility Rules (Mandatory on Every User-Facing Screen)
* **Touch Targets:** Minimum `48 x 48 dp` on Caretaker screens; **`64–80 dp` height** for all User Accessibility Mode actions (`START SESSION`, `DESCRIBE ROOM`, `ANSWER`, `REJECT`, `SOS`, `STOP`).
* **TalkBack / Screen Readers:** Every control and status card wraps in Flutter `Semantics(...)` with clear spoken labels and `liveRegion: true` for obstacle zones, incoming calls, map turns, and Gemini descriptions.
* **Font Scaling Safety:** All screens wrap body layouts in `SingleChildScrollView` and avoid clipped fixed-height boxes so Android `1.3x–2.0x` font scaling works cleanly.
* **Deaf-Blind Zero-Audio Guarantee:** When assigned `AssistiveProfile.deafBlind`, TTS audio is automatically locked OFF; alerts use distinct haptic patterns + high-contrast text cards only.

---

## 3. Navigation Graph & Role Pairing Flow

```text
+-----------------------------------------------------------------------------+
|                            SensoryPinApp (main.dart)                        |
|        First Launch / Signed Out -> RoleSelectionLoginScreen                |
|        Already Signed In -> Routes directly to CaretakerDashboardScreen     |
|                             OR UserAccessibilityHomeScreen (Locked)         |
+--------------------------------------+--------------------------------------+
                                       |
      +--------------------------------+--------------------------------+
      |                                |                                |
      v                                v                                v
+-----------------------+    +---------------------+    +-----------------------+
|   CARETAKER FLOW      |    | USER ACCESSIBILITY  |    |   DEVELOPER MODE      |
|                       |    | FLOW (Locked UI)    |    |   ("DEV" Toggle)      |
| 1. Gmail Sign-In /    |    |                     |    |                       |
|    Create Account     |    | 1. Login with same  |    | 1. DeveloperHomeScreen|
|                       |    |    Caretaker Gmail  |    |    (YOLOv8n / 26n,    |
| 2. Assign User & Fill |    |                     |    |     USB/Cam/Sim)      |
|    Details (Onboarding|    | 2. UserAccessibility|    |                       |
|    Wizard)            |    |    HomeScreen       |    | 2. PerceptionHudScreen|
|                       |    |    (Pin Connected?, |    |    (Bounding Boxes,   |
| 3. CaretakerDashboard |    |     Assigned Mode,  |    |     FPS, Simulator &  |
|    Screen             |    |     Start / SOS)    |    |     Virtual Switches) |
|    (Monitor status,   |    |                     |    +-----------------------+
|     edit User config, |    | 3. AssistiveSession |
|     test haptics,     |    |    Screen           |
|     handoff to User)  |    |    (Obstacles, Maps,|
+-----------------------+    |     Calls, Gemini)  |
                             +---------------------+
```

---

## 4. Screen-by-Screen UI Blueprint

### Screen 1: `RoleSelectionLoginScreen` (First Launch / Sign-In)

Clean entry screen deciding whether the device is being set up by a **Caretaker** or used by the **Wearer** (paired via the Caretaker's Gmail).

```text
+--------------------------------------------------+
| [SENSORY-PIN]                             [DEV]  |
+--------------------------------------------------+
|                                                  |
|        ASSISTIVE NAVIGATION COMPANION            |
|        Select who is using this device:          |
|                                                  |
| +----------------------------------------------+ |
| |  CARETAKER SETUP & MONITORING                | |
| |  Sign in with your Gmail to create/manage a  | |
| |  user profile, thresholds, and pin status.   | |
| |                             [ Caretaker -> ] | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |  USER ACCESSIBILITY MODE (WEARER)            | |
| |  Simplified locked interface. Sign in with   | |
| |  your caretaker's Gmail to load your profile.| |
| |                             [ User Mode -> ] | |
| +----------------------------------------------+ |
|                                                  |
+--------------------------------------------------+
```

#### Login Sub-Flows
* **Caretaker Gmail Login / Create Account:**
  * Input: `Caretaker Name`, `Caretaker Gmail (e.g. amith@gmail.com)`, and `4-Digit Caretaker Unlock PIN` (used to unlock User Accessibility Mode if editing is ever needed on the wearer's phone).
  * First time logging in with a new Gmail -> routes automatically to **`AssignUserSetupScreen`**.
  * Returning Caretaker Gmail -> routes straight to **`CaretakerDashboardScreen`**.
* **User Accessibility Mode Login:**
  * Input: **`Caretaker Gmail`** (matches the account created by the Caretaker).
  * If found -> immediately loads the Caretaker-assigned User Profile (`User Name`, `Navigation` or `Deaf-Blind` mode, thresholds, emergency contact, Gemini key) and enters **`UserAccessibilityHomeScreen`**.
  * If no Caretaker account exists yet for that Gmail -> shows a clear message instructing the Caretaker to set up the account first.

---

### Screen 2: `AssignUserSetupScreen` (Caretaker Creates & Configures Assigned User)

Shown when a Caretaker creates a new account, and re-openable anytime from the Caretaker Dashboard (`Edit Assigned User`).

```text
+--------------------------------------------------+
| <-  Assign & Configure User                      |
|     Caretaker: amith@gmail.com                   |
+--------------------------------------------------+
| 1. ASSIGNED USER DETAILS                         |
| User Full Name:  [ Arjun Kumar                 ] |
| Caretaker Phone (for SOS & Call priority):       |
| [ +91 XXXXX XXXXX                              ] |
|                                                  |
| 2. ACCESSIBILITY PROFILE (LOCKS USER AUDIO/UI)   |
| ( ) Navigation Mode (Haptics + Map + TTS Audio)  |
| (*) Deaf-Blind Mode (100% Silent Vibration Only) |
|                                                  |
| 3. OBSTACLE & HAPTIC CALIBRATION                 |
| Danger Distance:   [ 50 cm ]   <---o-----------> |
| Caution Distance:  [100 cm ]   <-----o---------> |
| Tactile Vibration:                  [ ON / OFF ] |
| Speech Rate (Nav Mode): [ 1.0x ]   <----o------> |
|                                                  |
| 4. GEMINI ROOM AI (#6)                           |
| Gemini API Key (Saved on device for User):       |
| [ ••••••••••••••••••••••••••••   (Eye) ] [Test]  |
|                                                  |
| 5. DEVICE PERMISSIONS (ONE-TIME SETUP)           |
| - Camera Access                  [Granted]       |
| - Phone State & Answer Calls     [Grant ->]      |
| - Google Maps Notification Sync  [Grant ->]      |
|                                                  |
| +----------------------------------------------+ |
| |        SAVE & LINK USER TO THIS GMAIL        | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

---

### Screen 3: `CaretakerDashboardScreen` (Caretaker Control & Status Hub)

After Caretaker completes user setup, this dashboard gives full operational control and live wearable diagnostics:

```text
+--------------------------------------------------+
| [CARETAKER]  amith@gmail.com       [DEV] [Logout]|
+--------------------------------------------------+
| ASSIGNED USER: ARJUN KUMAR   [DEAF-BLIND MODE]   |
| +----------------------------------------------+ |
| | WEARABLE PIN CONNECTION    [NOT CONNECTED]   | |
| | ESP32-S3 USB-OTG: Waiting for OTG cable      | |
| | Power/Battery: Standby  | Last Alert: None   | |
| +----------------------------------------------+ |
|                                                  |
| FEATURE READINESS                                |
| • Map Vibration Sync (#4)     [Ready]            |
| • Phone Call Guard (#3)       [Ready]            |
| • Gemini Room Describe (#6)   [API Key Set]      |
|                                                  |
| CARETAKER ACTIONS                                |
| [ Edit User Profile & Thresholds ]               |
| [ Test Left / Center / Right Vibrations ]        |
|                                                  |
| +----------------------------------------------+ |
| |  SWITCH THIS PHONE TO USER ACCESSIBILITY MODE| |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

**Why this button matters for demos & single-phone use:** On the wearer's own phone, the Caretaker can sign in once, verify USB + permissions + vibrations, and tap **`SWITCH THIS PHONE TO USER ACCESSIBILITY MODE`** to hand the phone to the user in locked mode!

---

### Screen 4: `UserAccessibilityHomeScreen` (Locked-Down User Landing View)

Designed strictly for limited-accessibility wearers. **No threshold sliders, no API key boxes, no settings menus, no model toggles.**

```text
+--------------------------------------------------+
| SENSORY-PIN        [Caretaker Unlock (Hold 3s)]  |
+--------------------------------------------------+
| +----------------------------------------------+ |
| | PIN STATUS:  CONNECTED  (ESP32-S3 USB)       | |
| | (or DISCONNECTED — Phone Camera Standby)     | |
| +----------------------------------------------+ |
|                                                  |
| User: Arjun Kumar   •   Caretaker: amith@...     |
| Assigned Mode: DEAF-BLIND (Silent Haptics Only)  |
|                                                  |
| ACTIVE FEATURES                                  |
| • Obstacle Guard:  Active (< 50cm Danger)        |
| • Map Navigation:  Vibration Sync Ready          |
| • Call Handling:   Pin Switches Active           |
| • Room Describe:   Gemini AI Ready               |
|                                                  |
| +----------------------------------------------+ |
| |                                              | |
| |         START ASSISTIVE NAVIGATION           | |
| |                                              | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |       SOS — ALERT / CALL CARETAKER           | |
| +----------------------------------------------+ |
+--------------------------------------------------+
```

**Safety Lock Behavior:**
* Tapping `Caretaker Unlock` casually does **not** exit User Mode — requires **Long Press (3 seconds)** + entering the Caretaker's **4-digit PIN** (or Caretaker Gmail re-verification) so the wearer never leaves Accessibility Mode by mistake.
* Even **without** tapping `START ASSISTIVE NAVIGATION`, pressing hardware `Switch 1` or `Switch 3` on a connected ESP32-S3 can jump directly into active assistance.

---

### Screen 5: `AssistiveSessionScreen` (Active Wearer Session)

Identical clean, zero-clutter layout with giant high-contrast cards, TalkBack live regions, and hardware-switch parity:

```text
+--------------------------------------------------+
| [DEAF-BLIND MODE]                 [USB: LIVE]    |
+--------------------------------------------------+
| +----------------------------------------------+ |
| |  OBSTACLE: CAUTION                           | |
| |  74.0 cm   (Ahead)                           | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |  MAP NAVIGATION (#4)                         | |
| |  <-  TURN LEFT IN 40 m                       | |
| |  (2 left vibration pulses sent)              | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |  GEMINI ROOM DESCRIPTION (#6)                | |
| |  "Open doorway 1.5m ahead slightly left;     | |
| |   wooden chair 75cm to your right."          | |
| +----------------------------------------------+ |
|                                                  |
| +----------------------------------------------+ |
| |        DESCRIBE ROOM (GEMINI AI)             | |
| +----------------------------------------------+ |
| +----------------------+ +---------------------+ |
| |   SOS CARETAKER      | |     STOP SESSION    | |
| +----------------------+ +---------------------+ |
+--------------------------------------------------+
```

#### Incoming Call Priority Override (`#3`)
When a phone call rings, the middle zone switches to a full-contrast `#A855F7` Call Override panel + rhythmic call-ring vibration cadence:
```text
+--------------------------------------------------+
|  INCOMING CALL: Caregiver (+91 98XXX XXXXX)      |
|  [     ANSWER CALL     ] [     REJECT CALL     ] |
|    (ESP32 Switch 1 Tap)    (ESP32 Switch 2 Tap)  |
+--------------------------------------------------+
```

---

### Screen 6 & 7: Developer Mode (`DeveloperHomeScreen` & `PerceptionHudScreen`)

Accessible via the **`DEV`** button on `RoleSelectionLoginScreen` or `CaretakerDashboardScreen` (hidden inside `UserAccessibilityHomeScreen` unless unlocked by Caretaker!):
* Keeps our current engineering screens intact:
  * **Model Selector:** `YOLOv8 Nano` vs `YOLO26 Nano`.
  * **Source Selector:** `ESP32-S3 Stream (Wired USB-OTG)`, `Phone Inbuilt Camera`, `Virtual Hardware Simulator`.
  * **Perception HUD:** Live bounding boxes, FPS badge, `DistanceIndicator`, `SimulatorControlPanel`.
  * **Virtual Hardware Switch Bar (`VirtualSwitchBar`):** Simulate `[BTN1: Action]`, `[BTN2: Mode]`, `[BTN3: Nav/SOS]`, Map Turns (`[L] [C] [R]`), and `Sim Incoming Call` without physical hardware.

---

## 5. Account, Pairing & Data Model Plan

### Role & Caretaker-User Account Schema (`lib/models/app_config.dart`)
```dart
enum AppRole {
  caretaker,          // Full configuration, user assignment & wearable monitoring
  userAccessibility,  // Locked simplified assistive UI fed by paired caretaker account
}

enum AssistiveProfile {
  navigation,         // Vibration + Map Turns + Optional TTS Audio
  deafBlind,          // 100% Silent Vibration-Only + High-Contrast Text Cards
}

class CaretakerAccount {
  final String caretakerEmail;      // Normalized lowercase Gmail (e.g., amith@gmail.com)
  final String caretakerName;
  final String unlockPin;           // 4-digit PIN to exit locked User Accessibility Mode
  final UserProfileConfig assignedUser;
}

class UserProfileConfig {
  final String userName;
  final AssistiveProfile activeProfile;
  final double dangerThresholdCm;   // default: 50.0
  final double cautionThresholdCm;  // default: 100.0
  final bool hapticsEnabled;        // default: true
  final bool ttsEnabled;            // default: true (forced false in deafBlind)
  final double ttsSpeechRate;       // default: 0.50
  final String caregiverPhone;
  final String geminiApiKey;        // stored locally; never exposed in User Mode
}
```

### Pairing & Persistence Strategy (`AuthProfileRepository`)
* **Phase 1 (Local Offline Store — Zero Cloud Dependencies Needed):**
  * Save `CaretakerAccount` records (keyed by `caretakerEmail`) + active session `{role, activeEmail}` locally in app files JSON (`caretaker_accounts.json`) via `ProfileStorageService`.
  * Enables full end-to-end testing immediately on one phone or emulator: Caretaker registers with `name@gmail.com`, fills assigned User details, switches to User Accessibility Mode (or logs in on User screen with `name@gmail.com`), and sees the locked user UI immediately.
* **Phase 2 (Multi-Device Cloud Sync Extension Point):**
  * Because UI screens read/write strictly through `AuthProfileRepository`, a second phase can swap in Firebase Auth (Google Sign-In) + Firestore keyed by `caretakerEmail` so a Caretaker on Phone A configures/monitors a Wearer on Phone B remotely without changing UI widgets.

---

## 6. Planned File Changes (`mobile_app/`)

| File | Action | Purpose |
|---|---|---|
| `lib/models/app_config.dart` | Update | Add `AppRole`, `AssistiveProfile`, `CaretakerAccount`, `UserProfileConfig`, `NavDirection`, `CallStatus` |
| `lib/services/profile_storage_service.dart` | New | Local JSON persistence for Caretaker Gmail accounts, assigned User profiles, and active session |
| `lib/controllers/perception_controller.dart` | Update | Caretaker login/assign user, User Gmail lookup, Caretaker PIN unlock, wearable status & virtual switch router |
| `lib/ui/theme/app_theme.dart` | Update | Add `callAccent` token and oversized accessible button styles |
| `lib/ui/screens/role_selection_login_screen.dart` | New | Role chooser + Caretaker Gmail / User Gmail login screens |
| `lib/ui/screens/assign_user_setup_screen.dart` | New | Caretaker onboarding / edit form for assigned User details, thresholds, permissions & Gemini key |
| `lib/ui/screens/caretaker_dashboard_screen.dart` | New | Caretaker live pin connection overview, feature readiness, vibration test & handoff to User Mode |
| `lib/ui/screens/user_accessibility_home_screen.dart` | New | Locked-down simplified wearer view showing USB connection status, assigned mode, Start & SOS |
| `lib/ui/screens/assistive_session_screen.dart` | New | Clean active session HUD (Obstacles, Maps `#4`, Call Override `#3`, Gemini `#6`, SOS) |
| `lib/ui/screens/home_screen.dart` | Update | Scoped as Developer Mode entry with exit button back to Role/Caretaker screen |
| `lib/ui/widgets/virtual_switch_bar.dart` | New | Virtual ESP32 switches + Map/Call simulators inside Developer Mode |
| `lib/main.dart` | Update | Restore saved session (`CaretakerDashboardScreen` / `UserAccessibilityHomeScreen` / `RoleSelectionLoginScreen`) |
| `test/widget_test.dart` | Update | Tests covering Caretaker Gmail onboarding, User Gmail pairing lock, and `DEV` toggle |

---

## 7. Phased Implementation Plan (After Plan Review)

1. **Step 1 — Account, Role & Persistence Layer (`#5`):** Implement `AppRole`, `CaretakerAccount`, `UserProfileConfig`, `ProfileStorageService`, and controller auth/pairing methods.
2. **Step 2 — Caretaker Setup & Dashboard (`#5`):** Build `RoleSelectionLoginScreen`, `AssignUserSetupScreen`, and `CaretakerDashboardScreen` with Gmail pairing + permission readiness cards.
3. **Step 3 — Locked User Accessibility Mode & Session UI (`#5`):** Build `UserAccessibilityHomeScreen` (with 3s + PIN Caretaker Unlock), `AssistiveSessionScreen`, and `DEV` route to `HomeScreen` / `PerceptionHudScreen`.
4. **Step 4 — Wire Hardware/Android Feature Services (`#3`, `#4`, `#6`):** Connect `CallManagerPlugin`, `MapNavListenerService`, and `GeminiVisionService` + TTS into `AssistiveSessionScreen` and Caretaker status telemetry.
5. **Step 5 — Accessibility & Verification:** Run `flutter analyze`, `flutter test`, TalkBack walkthrough on `emulator-5554` & Galaxy A54 5G, and build `--split-per-abi` APK before PR to `main`.
