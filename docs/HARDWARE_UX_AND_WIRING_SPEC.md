# Sensory-Pin: Finalized Scope, Hardware UX & Electrical Schematic Specification

> **Status:** `FINALIZED HARDWARE UX & SCOPE MASTER PLAN`  
> **Target Board:** **Freenove ESP32-S3 WROOM (`N16R8`)** running [`dual_camera_lidar.ino`](../Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino) (`v2.1.0-RELEASE`)  
> **Scope Consolidation:** Unifies `Assistive_Wearable_Feature_List.pdf`, Issues **`#3`**, **`#4`**, **`#5`**, **`#6`**, **`#7`**, **`#11`**, **`#16`**, [`NEXT_PHASE_PLAN.md`](NEXT_PHASE_PLAN.md), [`UI_DESIGN_PLAN.md`](UI_DESIGN_PLAN.md), and [`HARDWARE_ARCHITECTURE_GUIDE.md`](HARDWARE_ARCHITECTURE_GUIDE.md).  
> **Firmware Lock (`AGENTS.md` Section 2):** All existing camera/LiDAR/USB connections remain **100% unchanged**. No files inside `Hardware/Firmware/**` are modified without explicit owner approval.

---

## 1. Feature & Issue Consolidation (Finalized Project Plan)

Multiple PRs and planning docs previously split features across separate threads (`NEXT_PHASE_PLAN.md`, `UI_DESIGN_PLAN.md`, `PR #18`/`#19`, `PR #20`, and the original feature PDF). The table below locks the **official implementation scope** and resolves every overlap:

| Feature / Requirement | Source Ref | Final Decision | Hardware / Software Owner |
|---|---|---|---|
| **OV2640 Camera (`320x240` JPEG) + VL53L5CX `8x8` ToF LiDAR** | `v2.1.0`, PDF §A/C | **ACTIVE (Core Hardware)** — Replaces earlier Ultrasonic (`2–400 cm`) draft with superior `64`-zone ToF LiDAR | Existing `GPIO 4–18`, `21`, `47` *(Locked)* |
| **3× Spatial Haptic Feedback Motors (`Left`, `Center`, `Right`)** | `#11`, `#4`, PDF §D | **FINALIZED NOW** — 3 PWM outputs with low-side MOSFET/NPN drivers on `5V` bus | `GPIO 38` (L), `GPIO 39` (C), `GPIO 40` (R) |
| **3× Physical Tactile Switches (`ACTION`, `MODE`, `NAV/SOS`)** | `#3`, `#11`, PDF §A/F | **FINALIZED NOW** — Tactile distinct caps, `INPUT_PULLUP` + `100 nF` debounce | `GPIO 1`, `GPIO 14`, `GPIO 41` |
| **Onboard Mode & Status LEDs** | `v2.1.0`, `#11` | **ACTIVE** — `GPIO 2` (Blue heartbeat/alert) + `GPIO 48` (WS2812 RGB mode indicator) | Existing `GPIO 2` & `GPIO 48` *(0 extra pins)* |
| **Caretaker Gmail + Locked User Accessibility UI + Dev Mode** | `#5`, `PR #15` | **ACTIVE (`Tier 1`)** — Master UI spec finalized in [`UI_DESIGN_PLAN.md`](UI_DESIGN_PLAN.md) | `mobile_app/` |
| **Supabase Auth (Gmail), Postgres Schema, RLS & Realtime** | `#16` | **ACTIVE (`Tier 1`, Local-First)** — Follow [`AGENTS.md`](../AGENTS.md) Section 3 | `supabase/` + `mobile_app/` |
| **Silent Google Maps Turn-by-Turn Haptics** | `#4`, `PR #18/#19` | **ACTIVE (`Tier 1`)** — Implement directly inside the new UI architecture (`#5`) instead of reverted `PR #18` | Android `NotificationListenerService` + `HapticService` + USB TX |
| **Phone Call Detection & Physical Switch Answer/Reject/End** | `#3`, PDF §F | **ACTIVE (`Tier 1`)** — `TelecomManager` + `CALL:RING` override cadence | Android `CallManagerPlugin` + Switch `1`/`2` |
| **Multimodal Gemini Room & Hazard Describe** | `#6` | **ACTIVE (`Tier 1`)** — Live ESP32/Phone frame + LiDAR distance -> `gemini-2.5-flash` | `GeminiVisionService` + Switch `1` |
| **Emergency SOS Alert + Caretaker Notification** | `#5`, `#16`, PDF §E/H | **ACTIVE (`Tier 1`)** — Long-press `Switch 3` (`2.0 s`) or oversized SOS button | `sos_events` + Caretaker call/alert |
| **3D Wearable Enclosure (Blender `.blend` + `.stl`)** | `#7` | **ACTIVE (`Tier 1`)** — Sized around isolated motor pockets & tactile button caps | `Hardware/enclosure/` |
| **Essential-Needs Quick Phrases (`Water, Food, Toilet...`) & AAC TTS** | PDF §E/G | **DEFERRED (`Tier 2`)** — Scheduled after Core Navigation/Deaf-Blind/Call/Gemini work end-to-end | Future App + Tactile Menu |
| **Caregiver Text -> Vibrotactile Morse Code** | PDF §B/G | **DEFERRED (`Tier 2`)** — Rides directly on the same 3-motor driver (`GPIO 39`) later with zero wiring changes | Future Software Update |
| **Wireless Mode (BLE / Wi-Fi MJPEG / ESP-NOW / LiPo Battery)** | PDF §A/H, Guide §7 | **DEFERRED (`Tier 3`)** — Out of scope during Wired USB-OTG phase (`AGENTS.md` Section 5) | Post-Wired Hardware Rev |
| **On-Pin I2S Microphone** | PDF §A | **DROPPED FOR WIRED PHASE** — Phone microphone handles voice/calls natively; saves 3 I2S pins | Android Phone Hardware |

### Cleanup Summary for Existing GitHub PRs & Docs
* **Superseded Docs:** Reverted `docs/NAV_HAPTICS_DEVELOPMENT_PLAN.md` (`PR #18`/`#19`) targeted the temporary 2-screen Developer layout and should stay reverted; silent Maps navigation (`#4`) builds directly into [`UI_DESIGN_PLAN.md`](UI_DESIGN_PLAN.md) (`#5`).
* **Stale PR:** Close open **`PR #20`** (`dev` -> `docs/improve-readme`), which points in reverse of the `feature -> dev -> main` policy.
* **Single Hardware Truth:** This document (`docs/HARDWARE_UX_AND_WIRING_SPEC.md`) is the **exact wiring, current-budget, and hardware UX reference** for Issues **`#3`**, **`#4`**, **`#6`**, **`#7`**, and **`#11`**.

---

## 2. Exact ESP32-S3 Pin-to-Pin Assignment (Zero Existing Changes)

Verified directly against [`Hardware/pinouts/freenove_esp32_s3_pinout.jpg`](../Hardware/pinouts/freenove_esp32_s3_pinout.jpg) and [`dual_camera_lidar.ino`](../Hardware/Firmware/dual_camera_lidar/dual_camera_lidar.ino).

### 2A. Existing Locked Pins (DO NOT MODIFY)

| Subsystem | ESP32-S3 Pin | Signal / Function | Electrical / Bus Note |
|---|---|---|---|
| **OV2640 Camera (SCCB)** | `GPIO 4` | `CAM_SIOD` (SDA) | Hardware `I2C Port 1` (isolated from LiDAR) |
| **OV2640 Camera (SCCB)** | `GPIO 5` | `CAM_SIOC` (SCL) | Hardware `I2C Port 1` |
| **OV2640 Camera (Timing)** | `GPIO 6` | `CAM_VSYNC` | Frame vertical sync input |
| **OV2640 Camera (Timing)** | `GPIO 7` | `CAM_HREF` | Row active sync input |
| **OV2640 Camera (Timing)** | `GPIO 13` | `CAM_PCLK` | Pixel clock input |
| **OV2640 Camera (Clock)** | `GPIO 15` | `CAM_XCLK` | `20 MHz` LEDC Timer 0 output |
| **OV2640 Camera (Data)** | `GPIO 11, 9, 8, 10, 12, 18, 17, 16` | `Y2` (`D0`) – `Y9` (`D7`) | 8-bit DVP DMA parallel pixel bus |
| **VL53L5CX LiDAR (`8x8` ToF)** | `GPIO 21` | `I2C_SDA` (`Wire` Port 0) | `3.3V` logic, `400 kHz` Fast-Mode (`0x29`) |
| **VL53L5CX LiDAR (`8x8` ToF)** | `GPIO 47` | `I2C_SCL` (`Wire` Port 0) | `3.3V` logic, `400 kHz` Fast-Mode |
| **Native USB-OTG CDC** | `GPIO 19` (`D+`), `GPIO 20` (`D-`) | USB Full-Speed Data | Connected via USB-C OTG cable to Android phone (`921,600 baud`) |
| **Octal OPI PSRAM (8 MB)** | `GPIO 35, 36, 37` | Internal `OPI` bus | **Do not attach any external wire** |
| **Onboard Status LEDs** | `GPIO 2` / `GPIO 48` | Blue LED / `WS2812` RGB | Built-in indicators (`0` external wires needed) |
| **UART0 (CH340 Debug)** | `GPIO 43` (`TX`), `GPIO 44` (`RX`) | Secondary UART / Flashing | Keep free for bootloader logs & recovery |

### 2B. New Hardware UX Expansion Pins (6 Safe, Non-Strapping GPIOs)

| Component | ESP32-S3 Pin | Signal Name | Peripheral Mode | Hardware Notes |
|---|---|---|---|---|
| **Haptic Motor — LEFT** | **`GPIO 38`** | `MOTOR_LEFT_PWM` | `LEDC_CHANNEL_1` (`200 Hz` PWM) | Drives Low-Side MOSFET/NPN + `10 kΩ` gate pull-down. *(Keep onboard SD slot empty!)* |
| **Haptic Motor — CENTER** | **`GPIO 39`** | `MOTOR_CENTER_PWM` | `LEDC_CHANNEL_2` (`200 Hz` PWM) | Drives Low-Side MOSFET/NPN + `10 kΩ` gate pull-down. *(Keep onboard SD slot empty!)* |
| **Haptic Motor — RIGHT** | **`GPIO 40`** | `MOTOR_RIGHT_PWM` | `LEDC_CHANNEL_3` (`200 Hz` PWM) | Drives Low-Side MOSFET/NPN + `10 kΩ` gate pull-down. *(Keep onboard SD slot empty!)* |
| **Switch 1 (`ACTION`)** | **`GPIO 1`** | `BTN_ACTION` | `INPUT_PULLUP` (Active-LOW) | `ADC1_CH0` header pin -> Tactile Switch -> `GND` (+ `100 nF` debounce cap) |
| **Switch 2 (`MODE / CANCEL`)** | **`GPIO 14`** | `BTN_MODE` | `INPUT_PULLUP` (Active-LOW) | Bottom-left header pin -> Tactile Switch -> `GND` (+ `100 nF` debounce cap) |
| **Switch 3 (`NAV / SOS`)** | **`GPIO 41`** | `BTN_NAV_SOS` | `INPUT_PULLUP` (Active-LOW) | Right header pin -> Tactile Switch -> `GND` (+ `100 nF` debounce cap) |

### 2C. Intentionally Reserved / Avoided Pins
* **`GPIO 0` (`BOOT`), `GPIO 3` (`JTAG EN`), `GPIO 45` (`VDD_SPI`), `GPIO 46` (`LOG`):** Hardware strapping pins. **Never attach motors or external pull-ups here** (`GPIO 45` held HIGH at reset switches internal Flash/PSRAM rail to `1.8V` and prevents booting).
* **`GPIO 42`:** Kept open as **1 clean spare non-strapping GPIO** for future expansion.
* **`GPIO 38 / 39 / 40` SD-Slot Rule:** On the Freenove ESP32-S3 WROOM (`FNK0085`), `GPIO 38` (`SD_CMD`), `GPIO 39` (`SD_CLK`), and `GPIO 40` (`SD_DATA`) route to the rear microSD socket. Because Sensory-Pin streams directly over USB-OTG and does **not** insert an SD card, these 3 adjacent right-header pins are free for the 3-motor driver—provided `10 kΩ` pull-down resistors hold the driver gates firmly at `0V` during reset.

---

## 3. Electrical Schematic Diagrams (Pin-to-Pin & Current-Safe Drivers)

> [!CAUTION]
> **NEVER wire vibration motors directly to ESP32-S3 GPIO pins!**  
> An ESP32-S3 GPIO pin is rated for **`20 mA` recommended (`40 mA` absolute max)** at `3.3V`, whereas an ERM coin vibration motor draws **`60–90 mA` running / `120–150 mA` startup inrush** and generates inductive flyback spikes when switched off. Always use a **transistor/MOSFET low-side switch + flyback diode** powered from the **`5V` (`VBUS`) pin**, **not** the `3V3` LDO pin!

### 3A. Complete System Pin-to-Pin Wiring Diagram

```text
                       +---------------------------------------+
                       |   FREENOVE ESP32-S3 WROOM (N16R8)     |
                       |                                       |
 [3.3V] <--------------+ 3V3 (LDO Out)               GPIO 43/44+--> UART0 Debug (Keep Free)
                       |                             GPIO 1    +--> [SW1: ACTION] ----> GND
 [OV2640 Camera]       | GPIO 4, 5   (SCCB I2C1)     GPIO 2    +--> Onboard Blue LED
  (Onboard FPC)  <====>+ GPIO 6,7,13,15 (Sync/Clk)   GPIO 41   +--> [SW3: NAV/SOS] ---> GND
                       | GPIO 8-12,16-18 (DVP Data)  GPIO 40   +--> [Driver R] -> Motor RIGHT
                       |                             GPIO 39   +--> [Driver C] -> Motor CENTER
 [SW2: MODE] --------->+ GPIO 14                     GPIO 38   +--> [Driver L] -> Motor LEFT
   |                   |                             GPIO 35-37+--> Internal 8MB Octal PSRAM
  GND                  |                             GPIO 48   +--> Onboard WS2812 RGB LED
                       |                             GPIO 47   +--> VL53L5CX SCL (I2C0 400kHz)
                       |                             GPIO 21   +--> VL53L5CX SDA (I2C0 400kHz)
                       |                             GPIO 19/20+==> USB-C OTG Port (921600 baud)
 [Motor +5V Bus] <-----+ 5V (USB VBUS)               GND       +--> Common Ground Bus
                       +---------------------------------------+
                                 ||                              |
                                 || USB-C OTG Cable              v
                                 \/                     +-----------------+
                       +--------------------+           | VL53L5CX LiDAR  |
                       | Android Smartphone |           | VCC -> 3V3      |
                       | (OTG Host +5V Out) |           | GND -> GND      |
                       +--------------------+           | SDA -> GPIO 21  |
                                                        | SCL -> GPIO 47  |
                                                        +-----------------+
```

### 3B. Per-Channel Haptic Motor Driver Schematic (Build ×3 Identical Channels)

Each of the 3 channels (**Left = `GPIO 38`**, **Center = `GPIO 39`**, **Right = `GPIO 40`**) uses one identical low-side driver circuit sharing the bulk-filtered `5V` bus:

#### Preferred Option A: Logic-Level N-MOSFET (`AO3400A` / `IRLML2502` / `SI2302` — `< 0.1 mA` GPIO load)

```text
    5V Pin (ESP32 VBUS) o-----+-------+---------------------------+
                              |       |                           |
                            +---+   [===] C1: 100 uF (10V)      [===] C2: 100 nF
                            |   |   (Electrolytic, + to 5V)       |  (Ceramic)
              R_limit       |22 |     |                           |
              (0.5 W)       |ohm|     +-------------+-------------+---> GND
                            +---+                   |
                              |                     |
                              +--------+------------+ (Repeat for Ch L/C/R)
                              |        |            |
                              |      -----          |
                              |       / \   D1: 1N5819 Schottky (or 1N4148)
                              |      /---\  Cathode (stripe) to +5V/R_limit
                              |        |    Anode to Drain
                            ( M )      |
                         3V Coin       |
                         Vibration     |
                         Motor         |
                              |        |
                              +--------+
                              |  Drain (D)
                              | /
    GPIO 38 / 39 / 40 o--[220 ohm]--+-- Gate (G)   Q1: AO3400A / IRLML2502
                                    |              (Logic-Level N-MOSFET, Vgs_th ~1V)
                                  [10k ohm]
                                  (Pull-down: prevents floating buzz on boot)
                                    |
                                   GND <---- Source (S)
```

#### Common Lab Option B: NPN BJT (`2N2222A` / `S8050` / `BC337` — `2.6 mA` GPIO load)
If SMD MOSFETs aren't available in the lab, replace `Q1` and the `220 Ω` resistor with a standard through-hole **NPN transistor (`2N2222A` or `S8050`, rated `>= 500 mA`)**:
* `GPIO 38/39/40` ── `[ 1 kΩ ]` ──┬── **Base (B)** of `2N2222A` / `S8050`
* `Base (B)` ── `[ 10 kΩ ]` ── **`GND`** *(boot pull-down)*
* **Collector (C)** ── Motor `(−)` & Flyback Diode Anode
* **Emitter (E)** ── **`GND`**
* *(Note: `I_base = (3.3V - 0.7V) / 1000Ω = 2.6 mA`; with `hFE >= 50`, Collector safely sinks `> 130 mA`, easily saturating a `75 mA` coin motor. Total base current across all 3 channels = `7.8 mA`.)*

> **Why `R_limit = 22 Ω` on `5V` (`VBUS`)?**  
> Standard `1027` / `1030` / `1034` ERM coin motors are rated for **`3.0 V` (`~70–85 mA`, `R_coil ≈ 38–42 Ω`)**. Putting `22 Ω` in series from `5.0V` (`~4.8V` after USB/transistor drops) yields:
> $$I_{\text{motor}} \approx \frac{4.8\text{ V}}{40\ \Omega + 22\ \Omega} \approx 77\text{ mA}, \quad V_{\text{motor}} \approx 3.1\text{ V}$$
> This keeps the motor safely within its `3V` rating, limits locked-rotor current under `140 mA`, and **keeps 100% of motor load off the ESP32-S3's onboard `3.3V` LDO!** *(If you buy `5V`-rated pancake motors, reduce `R_limit` to `4.7 Ω` or `0 Ω`.)*

### 3C. Physical Tactile Switch Wiring (Build ×3 Identical Channels)

```text
   ESP32-S3 Internal 3.3V
           |
        [45 kOhm]  (Internal INPUT_PULLUP enabled in firmware)
           |
   GPIO 1 / 14 / 41 o----+---------------+
                         |               |
                      \                 === C_deb: 100 nF (Ceramic)
                       \  Tactile        |  (Hardware RC bounce filter)
                        | Switch         |
                         |               |
                        GND             GND
```
* **Closed (Pressed):** Pin reads `LOW` (`0V`), current through internal `45 kΩ` pull-up = `3.3V / 45 kΩ = 0.073 mA` (`73 µA`).
* **Open (Idle):** Pin reads `HIGH` (`3.3V`), capacitor absorbs mechanical contact chatter (`tau ≈ 4.5 ms`) before software debounce (`35 ms`).

---

## 4. Power & Current Budget (USB-C OTG Host Limits)

The **Android Smartphone** (e.g., Galaxy A54 5G) supplies **`5V` via USB-C OTG**. Standard USB 2.0 OTG ports guarantee **`500 mA`**, while modern USB-C phones commonly allow **`900 mA`**, though brief spikes above `600–700 mA` without bulk capacitance can trigger phone OTG over-current brownouts.

### 4A. Rail-by-Rail Current Breakdown

| Subsystem | Supply Rail | Typical Running Current | Peak / Inrush Current | Notes |
|---|---|---|---|---|
| **ESP32-S3 Dual-Core (`240 MHz`, Wi-Fi/BT OFF)** | `3.3V` LDO | `140 mA` | `180 mA` | Wired USB CDC active, wireless radios off |
| **OV2640 Camera (`QVGA` JPEG @ `20 MHz`)** | `3.3V` LDO | `90 mA` | `120 mA` | Continuous DVP + JPEG compression |
| **VL53L5CX `8x8` ToF LiDAR (`15 Hz`)** | `3.3V` LDO | `65 mA` | `95 mA` | `940 nm` VCSEL pulsed ranging |
| **GPIO 2 Blue LED + GPIO 48 WS2812 (`dim 15/255`)** | `3.3V` LDO | `8 mA` | `15 mA` | Keep WS2812 brightness capped (`<= 15%`) |
| **3× Tactile Switches (`GPIO 1, 14, 41`)** | `3.3V` LDO | `0 mA` | `0.22 mA` | Only when all 3 buttons held down |
| **`3.3V` LDO Subtotal (Core Sensing)** | **`3.3V` LDO** | **`~303 mA`** | **`~410 mA`** | Safely inside `500–800 mA` onboard LDO! |
| **Motor 1 (`LEFT`, `GPIO 38`)** | **`5V` VBUS** | `75 mA` | `115 mA` | Buffered by `C1 = 100 µF` + `22 Ω` series resistor |
| **Motor 2 (`CENTER`, `GPIO 39`)** | **`5V` VBUS** | `75 mA` | `115 mA` | Same driver stage |
| **Motor 3 (`RIGHT`, `GPIO 40`)** | **`5V` VBUS** | `75 mA` | `115 mA` | Same driver stage |

### 4B. Operating Scenario Totals & Firmware Power Rules

| Operating Scenario | Active Motors | Total USB-C OTG Draw (Avg / Peak) | Status vs `500 mA` USB Limit |
|---|---|---|---|
| **Normal Navigation (Clear Path)** | `0` | **`303 mA`** / `410 mA` | Safe (`~197 mA` headroom) |
| **Single Directional Obstacle / Map Turn** | `1` (`L`, `C`, or `R`) | **`378 mA`** / `485 mA` | Safe (`100 µF` absorbs inrush) |
| **Incoming Call Ring (`CALL:RING`)** | `1` at a time (Alternating `L <-> R`) | **`378 mA`** / `485 mA` | Safe — motors never turn ON simultaneously |
| **SOS / Critical Multi-Motor Burst** | `3` (Capped **`65%` PWM**, **`15 ms` stagger**) | **`450 mA`** / `560 mA` *(capped)* | Safe with soft-start stagger + bulk cap |

**Mandatory Firmware Current-Safety Guards (when Phase B firmware is approved):**
1. **Multi-Motor PWM Cap:** When >= 2 motors run simultaneously (e.g., `Arrived` or `SOS`), cap PWM duty cycle to **`<= 70%` (`178 / 255`)** and stagger turn-on by **`15 ms`** between `GPIO 38 -> 39 -> 40` so startup inrush spikes never stack.
2. **Hard Pulse Watchdog:** Core 0 haptic engine enforces `max_pulse_ms <= 2000 ms` on every command so no motor stays latched ON if USB disconnects mid-pulse.
3. **WS2812 Brightness Cap:** Limit `GPIO 48` NeoPixel intensity to `<= 15%` (`~5 mA`) to preserve USB headroom and avoid glare on clothing.

---

## 5. Complete Hardware UX Design (Ergonomics, Tactile Codes & State Machine)

### 5A. Physical Ergonomics & Acoustic/Vibration Isolation (For Issue `#7` CAD)
* **Wearable Orientation (Chest Pin):**
  * **Left Motor (`GPIO 38`):** Inner-left chest backing plate.
  * **Center Motor (`GPIO 39`):** Center-bottom backing plate.
  * **Right Motor (`GPIO 40`):** Inner-right chest backing plate.
  * **Optical Isolation:** Seat coin motors inside **silicone/EVA foam pockets against the rear skin/shirt plate** rather than glued to the ESP32/OV2640 PCB—otherwise `200 Hz` vibration smears camera JPEG frames during YOLO inference.
* **Blind-Friendly Tactile Button Geometry:**
  * **Top-Right Edge — `SW1 ACTION` (`GPIO 1`):** **Raised Round Dome Cap** *(most-used thumb/index action: Gemini Room Describe / Answer Call)*.
  * **Top-Left Edge — `SW2 MODE / CANCEL` (`GPIO 14`):** **Wide Flat Bar Cap** *(unmistakable cancel/mode bar: Switch Mode / Reject or End Call / Stop Audio)*.
  * **Recessed Side Slot — `SW3 NAV / SOS` (`GPIO 41`):** **Recessed Guarded Ridge Cap** *(easy intentional finger press for Map Re-pulse, requires deliberate `2.0 s` hold for SOS so brushing against bags/walls never triggers false alarms)*.

### 5B. Tactile Haptic Vocabulary & Strict Alert Priority Hierarchy

A blind or deaf-blind user **must never confuse** an obstacle warning with a map turn or incoming phone call. Every pattern has a unique motor target, pulse count, and strict preemption level:

| Priority | Alert Category | Motor Target | Exact Tactile Waveform | Onboard LED (`GPIO 48` / `GPIO 2`) |
|---|---|---|---|---|
| **P0 (Highest)** | **SOS Triggered (`2.0 s` Hold)** | **All 3 (`L+C+R`)** *(65% PWM staggered)* | `3 × [250 ms ON / 120 ms OFF]` strong triple burst | Solid Red (`GPIO 48`) + Rapid Blue (`GPIO 2`) |
| **P1** | **Incoming Call (`CALL:RING`)** | **Alternating `L <-> R`** | `[L 220 ms -> R 220 ms -> pause 700 ms]` repeating | Pulsing Purple (`GPIO 48`) |
| **P2** | **Danger Obstacle (`< 50 cm`)** | **Hazard Zone (`L`, `C`, or `R`)** | Urgent double-pulse: `[100 ms ON / 80 ms OFF / 100 ms ON]` every `450 ms` | Red (`GPIO 48`) + `GPIO 2` HIGH |
| **P3** | **Map Turn Cue (`#4`)** | `LEFT`: `L` / `RIGHT`: `R` / `ARRIVED`: `L+R` | `LEFT`/`RIGHT`: 2 crisp pulses (`180 ms / 100 ms / 180 ms`)<br>`STRAIGHT`: 1 gentle `100 ms` on `C`<br>`ARRIVED`: 3 ascending pulses (`L -> C -> R`) | Brief Cyan/Green flash (`GPIO 48`) |
| **P4** | **Button Click & Gemini Ack** | **Center (`GPIO 39`)** | Press Ack: instant crisp `35 ms` tick<br>`AI:THINK`: `60 ms` tick; `AI:READY`: double `60 ms` tick | White blink (`GPIO 48`) |
| **P5 (Lowest)** | **Caution Obstacle (`50–100 cm`)** | **Hazard Zone (`L`, `C`, or `R`)** | Gentle slow pulse: `120 ms ON` every `900 ms` | Amber (`GPIO 48`) |

> **Spatial Zone Resolution (How L / C / R Is Chosen Today vs Future Firmware):**  
> Current `v2.1.0` firmware sends 1 global `closest_dist_mm` across all 64 VL53L5CX zones. In **Phase 1 (Zero Firmware Change)**, Android maps the closest dangerous YOLO detection box (`bbox.centerX < 0.33` -> `LEFT`, `0.33..0.66` -> `CENTER`, `> 0.66` -> `RIGHT`) paired with LiDAR `closest_dist_mm`! When firmware Phase B is approved later, Core 0 can also split the `8×8` VL53L5CX grid directly into `Cols 0–2` (Left), `Cols 3–4` (Center), and `Cols 5–7` (Right) for dark/non-YOLO obstacles.

### 5C. Complete State × Switch Action Matrix

| Physical Switch | Idle / Assistive Nav | Incoming Call *(P1 Override)* | Active Call Ongoing | Gemini / TTS Speaking | USB Disconnected *(ESP32 Failsafe)* |
|---|---|---|---|---|---|
| **`SW1: ACTION`** (`GPIO 1`) | **Tap:** Trigger **Gemini Room Describe** (`#6`) | **Tap:** **Answer Call** (`#3`) | **Long (`1.5 s`):** **End Call** | **Tap:** Repeat last Gemini description | **Tap:** `35 ms` ack + blink RGB *(no phone link)* |
| **`SW2: MODE`** (`GPIO 14`) | **Tap:** Cycle `Navigation` <-> `Deaf-Blind` *(updates `GPIO 48`)* | **Tap:** **Reject / Decline Call** | **Tap:** **End Call** | **Tap:** Stop TTS immediately | **Tap:** Toggle local offline LiDAR buzz (`< 50 cm`) |
| **`SW3: NAV/SOS`** (`GPIO 41`) | **Tap:** Re-pulse current **Map Turn + Distance**<br>**Hold (`2.0 s`):** **Trigger SOS** | **Hold (`2.0 s`):** **Trigger SOS** | **Tap:** Mute / Unmute Mic<br>**Hold (`2.0 s`):** **SOS** | **Tap:** No-op<br>**Hold (`2.0 s`):** **SOS** | **Hold (`2.0 s`):** Local P0 alarm burst + `GPIO 2` flash |

**Instant Local Tactile Feedback Guarantee:** Core 0 fires the `35 ms` Center-motor click **immediately upon debounced button detection** (`< 10 ms` latency), and fires a distinct double-tick at `1.5 s` / `2.0 s` hold thresholds **without waiting for release**, so blind wearers feel exact confirmation without counting seconds in their head.

---

## 6. Bi-Directional USB-OTG Serial Protocol (Planned Phase B Upgrade)

* **Current Production (`v2.1.0-RELEASE` — Unchanged Until Owner Approval):**  
  `[4-byte uint32 LE JPEG_len] [2-byte uint16 LE closest_dist_mm] [Raw JPEG bytes]` @ `921,600 baud`.
* **Planned Bi-Directional Extension (`Issue #11` + `mobile_app/lib/services/usb_stream_service.dart`):**
  1. **ESP32 -> Android (`TX` protected by FreeRTOS Mutex):**
     * Video frames keep `JPEG_len` in `1,000 .. 150,000`.
     * Control events use magic header `0xA55A0001` (impossible JPEG length) + `[1-byte uint8 len]` + `[ASCII event]` (e.g., `BTN:ACTION:TAP`, `BTN:MODE:TAP`, `BTN:NAV:TAP`, `BTN:NAV:SOS`, `BTN:ACTION:LONG`).
  2. **Android -> ESP32 (`RX` non-blocking line parser on Core 0):**
     * Explicit PWM command: `H:<L>,<C>,<R>,<ms>\n` (values `0–255`, watchdog-clamped `<= 2000 ms`, multi-motor cap `<= 178`).
     * High-level semantic cues: `NAV:L\n`, `NAV:R\n`, `NAV:S\n`, `NAV:A\n`, `CALL:RING\n`, `CALL:STOP\n`, `AI:THINK\n`, `AI:READY\n`, `MODE:NAV\n`, `MODE:DEAFBLIND\n`, `SOS:ON\n`.

---

## 7. Phased Execution Checklist

1. **Mobile App & Backend (`mobile_app/` & local `supabase/`, NO firmware edits):**
   * Implement `#5` Caretaker/User UI + `#16` local-first Supabase repository + `#4` Silent Maps Nav + `#3` Call Guard + `#6` Gemini Room Describe, plus Virtual Switch Tester (`BTN1/2/3`) & USB TX command emitter.
2. **Hardware Bench Prototype (Breadboard / Perfboard):**
   * Wire `3×` switch circuits (`GPIO 1, 14, 41`) and `3×` MOSFET/NPN motor drivers (`GPIO 38, 39, 40` on `5V` bus with `22 Ω` + `1N5819` + `100 µF`), verify zero SD card inserted, and measure USB current with inline USB meter (`< 500 mA` avg).
3. **Owner-Approved Firmware Upgrade (`Hardware/Firmware/**`):**
   * Request explicit approval from `@amith-exe`, implement Core 0 debounce + LEDC motor engine + USB RX/TX framing, verify `pio run -d "Hardware\Firmware"`, and commit as a dedicated `firmware(ux): ...` commit.
4. **3D Enclosure (`Hardware/enclosure/`, Issue `#7`):**
   * Model `front_shell.stl`, `back_shell.stl`, and `button_caps.stl` in Blender (`mm` scale) matching the isolated rear motor pockets, `>= 45°` VL53L5CX cone, and bottom USB-C strain relief.
