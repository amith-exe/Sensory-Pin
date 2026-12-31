# Sensory-Pin: Next Phase Implementation Plan (Wired System v2)

This document defines the prioritized roadmap, complete **App User Flow**, **Hardware Switch User Flow**, and technical architecture for the next phase of **Sensory-Pin** on the **`dev`** branch.

> **Finalized Hardware UX & Electrical Schematic:** See [`docs/HARDWARE_UX_AND_WIRING_SPEC.md`](HARDWARE_UX_AND_WIRING_SPEC.md) for the consolidated feature triage across all open issues, exact ESP32-S3 pin-to-pin wiring (`3` haptic motors + `3` tactile switches), MOSFET/NPN motor driver schematic, and USB-C OTG current budget.

---

## 🎯 Priority Order

### High Priority (Build Now — Wired USB-OTG Phase)
1. **End-User Assistive UI + `Developer Mode` Separation** (`mobile_app/`)
2. **Phone Call Attending & Hardware Switch Control** (Android `TelecomManager` + ESP32 physical buttons)
3. **Silent Map Navigation via Vibration** (Android Google Maps `NotificationListenerService` → Left/Center/Right vibration pulses without audio disturbance)
4. **Gemini Room / Scene Describe** (Live ESP32/Phone camera frame → Gemini API spatial description)
5. **Hardware Tactile Switches & Spatial Vibration Motor Integration** *(requires explicit owner permission before editing `Hardware/Firmware/`)*

### Low Priority / Deferred
* **AAC Quick-Phrase System** *(deferred after core Navigation/Deaf-Blind, Call, Map, and Gemini features)*
* **Wireless Migration** (Wi-Fi streaming, ESP-NOW, BLE, battery management — deferred as last priority)

---

## 1. End-User App User Flow & Developer Mode Separation

```text
+-------------------------------------------------------------------------+
|                       APP LAUNCH (User Mode Default)                    |
+------------------------------------+------------------------------------+
                                     |
        +----------------------------+----------------------------+
        | (Default View)                                          | (Tap "DEV" icon in top bar)
        v                                                         v
+---------------------------------------+       +---------------------------------------+
|         USER ASSISTIVE HOME           |       |           DEVELOPER MODE              |
|                                       |       |  (Existing Engineering Interface)     |
| 1. Profile Mode:                      |       |                                       |
|    • [Navigation Mode] (Vib + Opt TTS)|       | • Model: [YOLOv8n] vs [YOLO26n]       |
|    • [Deaf-Blind Mode] (100% Silent)  |       | • Source: [ESP32 USB] / [Phone Cam]   |
|                                       |       |           / [Virtual Simulator]       |
| 2. Map Navigation Sync:               |       |                                       |
|    • Google Maps Notification Sync    |       | -> Opens Live Perception HUD:         |
|    • Converts turns -> Left/Center/   |       |    Bounding Boxes + FPS + Slider      |
|      Right vibration (zero sound)     |       +---------------------------------------+
|                                       |
| 3. Call Guard & Hardware Link:        |
|    • Phone Call permission status     |
|    • ESP32 USB-OTG connection pill    |
|                                       |
| 4. Gemini Room AI:                    |
|    • API Key config (stored locally)  |
|                                       |
|      [ START ASSISTIVE SESSION ]      |
+-------------------+-------------------+
                    |
                    v
+-------------------------------------------------------------------------+
|                      ACTIVE ASSISTIVE SESSION SCREEN                    |
|   (Clean high-contrast UI — no bounding-box clutter for end users)      |
+-------------------------------------------------------------------------+
| • Live Obstacle Bar: Safe (>100cm) / Caution (50-100cm) / Danger (<50cm)|
| • Active Map Turn Banner: e.g., "← TURN LEFT IN 40m" (pulses L motor)   |
| • Hardware Event Log: Shows ESP32 switch presses & vibration sent       |
| • Big Tactile Button: [ DESCRIBE ROOM (GEMINI AI) ]                     |
|                                                                         |
|   +-------------------------------+   +-----------------------------+   |
|   | EVENT: INCOMING CALL DETECTED |   | EVENT: GEMINI ROOM DESCRIBE |   |
|   | • Overrides normal nav buzz   |   | • Grabs current ESP32/Cam   |   |
|   | • Plays Call Ring Cadence     |   |   JPEG frame                |   |
|   | • Shows [ANSWER] / [REJECT]   |   | • Gemini API returns concise|   |
|   |   OR waits for ESP32 Switch   |   |   2-sentence spatial layout |   |
|   +-------------------------------+   |   (Door, chairs, clear path)|   |
|                                       | • Reads via TTS (Nav Mode)  |   |
|                                       |   or displays card + pulse  |   |
|                                       +-----------------------------+   |
+-------------------------------------------------------------------------+
```

### App Mode Breakdown
1. **User Mode (Default):**
   * **Navigation Mode:** Real-time obstacle proximity alerts + silent Google Maps turn vibration cues + incoming call handling + Gemini Room Describe (spoken via TTS + on-screen card).
   * **Deaf-Blind Mode:** 100% vibration-only operation with zero speaker dependency + high-contrast text cards for Gemini room layout, calls, and turn instructions.
2. **Developer Mode (Moved Current Interface):**
   * Accessed via a **`DEV`** button/toggle in the top bar.
   * Preserves our current engineering tools unchanged: **YOLOv8 Nano vs YOLO26 Nano** selector, **ESP32-S3 USB / Phone Inbuilt Camera / Virtual Hardware Simulator** toggle, live bounding boxes, FPS counter, and LiDAR slider/Auto-Walk.

---

## 2. Hardware Switch User Flow (ESP32-S3 Physical Switches)

Designed around **3 tactile switches** (`INPUT_PULLUP` active-LOW to `GND`) on safe, camera-isolated pins (`GPIO 1`, `GPIO 14`, `GPIO 41`). *(If using 2 switches, `NAV/SOS` can map to long-press / double-press combinations.)*

| Switch | Idle / Navigating | Incoming Call *(Priority Override)* | Active Call Ongoing | Gemini / Audio Speaking |
|---|---|---|---|---|
| **Switch 1 (`ACTION`)**<br>*(Proposed `GPIO 1`)* | **Single Press:** Trigger **Gemini Room Describe** | **Single Press:** **Answer Call** | **Long Press (1.5s):** **End Call** | **Single Press:** Repeat last Gemini description |
| **Switch 2 (`MODE / CANCEL`)**<br>*(Proposed `GPIO 14`)* | **Single Press:** Cycle Mode (`Navigation` ↔ `Deaf-Blind` ↔ `Standby`) | **Single Press:** **Reject / Decline Call** | **Single Press:** **End Call** | **Single Press:** Stop audio immediately |
| **Switch 3 (`NAV / SOS`)**<br>*(Proposed `GPIO 41`)* | **Single Press:** Re-pulse current **Map Turn + Distance**<br>**Long Press (2s):** **SOS Alert** | **Long Press (2s):** **SOS Alert** | **Single Press:** Mute / Unmute | **Single Press:** No-op |

### Distinct Vibration Signatures (No Confusion Between Alerts)

| Alert Type | Vibration Pattern | Hardware Motor Target |
|---|---|---|
| **Obstacle Caution (`50–100 cm`)** | Slow single pulse (`120 ms` every `800 ms`) | Left / Center / Right zone |
| **Obstacle Danger (`< 50 cm`)** | Rapid urgent double-pulse (`100 ms ON / 100 ms OFF`) | Left / Center / Right zone |
| **Map: Turn Left** | **2 crisp pulses** (`180 ms - pause - 180 ms`) | **Left** motor |
| **Map: Turn Right** | **2 crisp pulses** (`180 ms - pause - 180 ms`) | **Right** motor |
| **Map: Straight / Arrived** | Straight = `1 soft pulse`; Arrived = `3 celebratory pulses` | **Center** / Both L+R |
| **Incoming Call** | **Rhythmic ring cadence** (`buzz-buzz ... pause ... buzz-buzz`) | Alternating Left ↔ Right |
| **Gemini Thinking / Ready** | Short single tick (`60 ms`) on trigger, double-tick when ready | Center |

---

## 3. Technical Architecture Plan

### Phase A: Mobile App Implementation (`mobile_app/` — No Firmware Changes Needed)
1. **UI Refactor:**
   * Create `UserHomeScreen` & `AssistiveSessionScreen` as the default entry experience.
   * Move existing `HomeScreen` + `PerceptionHudScreen` into `Developer Mode`.
   * Add a **Virtual Hardware Switch Tester** inside Simulator / Developer tools so teammates without physical switches can simulate `BTN:ACTION`, `BTN:MODE`, `BTN:SOS` taps.
2. **Phone Call Attending (`MainActivity.kt` + `CallService`):**
   * Android `PhoneStateListener` / `TelephonyCallback` (`READ_PHONE_STATE`) + `TelecomManager` (`ANSWER_PHONE_CALLS`) to detect incoming/active calls and answer/reject/end programmatically.
3. **Silent Map Navigation (`NotificationListenerService`):**
   * Android service reading active **Google Maps** navigation notifications (`com.google.android.apps.maps`) in real time (zero paid Maps API key required).
   * Parses turn keywords (`left`, `right`, `u-turn`, `straight`, `arrived`, distance in `m`/`ft`) and dispatches directional vibration patterns silently.
4. **Gemini Room Describe (`GeminiVisionService`):**
   * Captures current JPEG frame (from ESP32-S3 stream or phone camera) + `latestDistanceMm`.
   * Sends multimodal image + concise spatial navigation prompt to **Gemini API** (`gemini-2.5-flash`) using a user-configured API key stored locally on device.
   * Outputs a concise 1–2 sentence room & hazard description via offline Android `TextToSpeech` (Navigation Mode) and high-contrast card + haptic pulse (Deaf-Blind Mode).

### Phase B: Firmware & Hardware Upgrade *(Pending Owner Approval per `AGENTS.md`)*

> [!CAUTION]
> Per [`AGENTS.md`](../AGENTS.md), **do NOT edit `Hardware/Firmware/**` until the repository owner explicitly approves hardware wiring and firmware changes.**

* **Proposed Free GPIOs on Freenove ESP32-S3 WROOM N16R8:**
  * **Switches (`INPUT_PULLUP`):** `GPIO 1` (Action), `GPIO 14` (Mode/Cancel), `GPIO 41` (Nav/SOS).
  * **Motors (PWM via transistor/MOSFET + flyback diode):** `GPIO 38` (Left), `GPIO 39` (Center), `GPIO 40` (Right).
  * *(Leaves OV2640 `GPIO 4–18`, VL53L5CX `GPIO 21/47`, Octal PSRAM `GPIO 35–37`, USB `GPIO 19–20`, and Status LED `GPIO 2` completely untouched.)*
* **Bi-directional USB-Serial Protocol (`921,600 baud`):**
  * **ESP32 → Phone:** Existing `[4B len][2B dist_mm][JPEG]` video packets + framed button events (`BTN:ACTION`, `BTN:MODE`, `BTN:SOS`).
  * **Phone → ESP32:** Newline-delimited motor/alert commands (e.g., `H:<L>,<C>,<R>,<ms>\n`, `NAV:LEFT\n`, `CALL:RING\n`).
