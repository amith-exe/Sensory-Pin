# Sensory-Pin: Hardware Architecture & Engineering Deep-Dive

---

## 📌 1. System Pinout Diagram

Below is the verified hardware pinout diagram of the **Freenove ESP32-S3 WROOM** board utilized in the Sensory-Pin assistive wearable pin:

![Freenove ESP32-S3 WROOM Pinout](../Hardware/pinouts/freenove_esp32_s3_pinout.jpg)

### Pin Allocation & Collision-Free Architecture

To ensure zero bus collisions between the high-speed camera, the 8×8 multizone Time-of-Flight (ToF) LiDAR sensor, the onboard PSRAM, and USB communications, the pins are strictly segmented into isolated hardware domains:

| Peripheral / Interface | Physical GPIO Pins | Hardware Function | Bus Type |
|---|---|---|---|
| **VL53L5CX ToF LiDAR (I2C)** | **GPIO 21** | I2C Serial Data (`Wire` Port 0) | Dedicated I2C |
| **VL53L5CX ToF LiDAR (I2C)** | **GPIO 47** | I2C Serial Clock (`Wire` Port 0, 400 kHz) | Dedicated I2C |
| **Status Feedback LED** | **GPIO 2** | Onboard Blue Alert LED (`LED ON`) | Digital GPIO Output |
| **OV2640 Camera SCCB Bus** | **GPIO 4 (SIOD), GPIO 5 (SIOC)** | Camera Register Configuration | Hardware I2C Port 1 |
| **OV2640 Camera Clock & Sync** | **GPIO 15 (XCLK), GPIO 13 (PCLK), GPIO 7 (HREF), GPIO 6 (VSYNC)** | High-speed Clock & Frame Synchronization | DVP Timing Bus |
| **OV2640 Camera Data Bus** | **GPIO 11, 9, 8, 10, 12, 18, 17, 16** | 8-bit Parallel Pixel Data (`Y2`–`Y9`) | DVP Parallel Bus (DMA) |
| **Octal PSRAM (Internal)** | **GPIO 35, 36, 37** | 8 MB High-Speed Memory Bus | Octal SPI (OPI, 80 MHz) |
| **Native USB-Serial/JTAG CDC** | **GPIO 19 (D+), GPIO 20 (D-)** | High-throughput USB PC Link (921,600 baud) | USB 2.0 Full-Speed OTG |
| **Secondary UART (CH340)** | **GPIO 43 (U0TXD), GPIO 44 (U0RXD)** | Programming & Bootloader Diagnostics | Hardware UART0 |
| **Onboard RGB LED** | **GPIO 48** | Addressable WS2812 Smart LED | Single-wire RMT |

---

## 🧠 2. ESP32-S3 Microcontroller & Memory Architecture

The **ESP32-S3** (QFN56 revision v0.2) is a dual-core 32-bit MCU optimized for edge AI and computer vision.

```text
+-------------------------------------------------------------------------------+
|                           ESP32-S3 SILICON DIE                                |
|                                                                               |
|   +-----------------------------+         +-------------------------------+   |
|   |    CORE 0 (APP_CPU)         |         |     CORE 1 (PRO_CPU)          |   |
|   |    Xtensa LX7 @ 240 MHz     |         |     Xtensa LX7 @ 240 MHz      |   |
|   |    Hardware FPU + Vector AI |         |     Hardware FPU + Vector AI  |   |
|   +--------------+--------------+         +---------------+---------------+   |
|                  |                                        |                   |
|                  +--------------------+-------------------+                   |
|                                       |                                       |
|                  +--------------------+--------------------+                  |
|                  |     INTERNAL HIGH-SPEED SRAM (512 KB)   |                  |
|                  |   • 384 KB DRAM (Stacks & Heap)         |                  |
|                  |   • 128 KB IRAM (ISRs & DMA Buffers)    |                  |
|                  +--------------------+--------------------+                  |
|                                       |                                       |
|           +---------------------------+---------------------------+           |
|           |                                                       |           |
|           v                                                       v           |
| +-----------------------------------+   +-----------------------------------+ |
| |   EXTERNAL 8 MB OCTAL PSRAM       |   |      EXTERNAL 16 MB QUAD FLASH    | |
| | • OPI DDR Interface (80 MHz)      |   | • QIO Interface                   | |
| | • GPIO 35, 36, 37                 |   | • Firmware code & partitions      | |
| | • Holds Camera Frame Buffers      |   | • Bootloader & SPIFFS             | |
| +-----------------------------------+   +-----------------------------------+ |
+-------------------------------------------------------------------------------+
```

### Memory Hierarchy Breakdown

#### 1. Internal SRAM (512 KB)
* **384 KB DRAM (Data RAM):** Used for dynamic heap memory, FreeRTOS task stacks, interrupt contexts, and system buffers.
* **128 KB IRAM (Instruction RAM):** Holds time-critical interrupt service routines (ISRs) and functions that must execute without waiting for SPI bus cache latency.

#### 2. External 8 MB Octal (OPI) PSRAM (Why It is Mandatory)
A common failure point on ESP32 microcontrollers running computer vision is running out of internal memory (**OOM Heap Exhaustion**). 
* An uncompressed $320\times 240$ frame in RGB565 takes $153.6\text{ KB}$. In RGB888, it takes $230.4\text{ KB}$.
* Running double-buffered or triple-buffered video (`fb_count = 2`) would consume $300\text{ KB} - 460\text{ KB}$ of memory—instantly exhausting internal SRAM and crashing the FreeRTOS kernel.
* By equipping the **Freenove N16R8** with **8 MB of Octal (OPI) PSRAM**, the firmware sets:
  ```cpp
  config.fb_location = psramFound() ? CAMERA_FB_IN_PSRAM : CAMERA_FB_IN_DRAM;
  ```
  This relocates all camera frame buffers into external high-speed PSRAM running at $80\text{ MHz}$ over an 8-bit bus, keeping 100% of internal SRAM free for task scheduling, I2C buffers, and USB communication.

#### 3. 16 MB Quad SPI (QIO) Flash
* Stores the compiled firmware binary (`firmware.bin`), bootloader, partition table (`default_16MB.csv`), and optional SPIFFS/LittleFS storage.

---

## 📷 3. Camera Interface & High-Speed Data Transfer

### What Type of Connection Does the Camera Use?
The OV2640 camera does **NOT** use SPI, UART, or I2C for image transmission. Instead, it utilizes an **8-bit DVP (Digital Video Port) Parallel Bus** paired with Direct Memory Access (DMA):

```text
+-----------------------+                            +-------------------------+
|     OV2640 SENSOR     |                            |      ESP32-S3 DMA       |
|                       |  XCLK (20 MHz Master Clock)|                         |
|                       | <------------------------- | GPIO 15 (LEDC Timer)    |
|                       |                            |                         |
|                       |  PCLK (Pixel Clock)        |                         |
|                       | -------------------------> | GPIO 13                 |
|                       |                            |                         |
|                       |  VSYNC (Frame Start)       |                         |
|                       | -------------------------> | GPIO 6                  |
|                       |                            |                         |
|                       |  HREF (Row Active)         |                         |
|                       | -------------------------> | GPIO 7                  |
|                       |                            |                         |
|                       |  8-bit Data: Y2 - Y9       |                         |
|                       | =========================> | GPIO 11,9,8,10,12,18,17 |
|                       |   (1 Byte per PCLK tick)   |                         |
|                       |                            |                         |
|                       |  SCCB (I2C Control Bus)    |                         |
|                       | <========================> | GPIO 4 (SIOD), 5 (SIOC) |
+-----------------------+                            +------------+------------+
                                                                  |
                                                                  v (Direct DMA)
                                                     +-------------------------+
                                                     |    8 MB OCTAL PSRAM     |
                                                     |   Frame Buffer 0 & 1    |
                                                     +-------------------------+
```

### How Image Data Transfer Actually Happens:
1. **Clock Generation (`XCLK`):** The ESP32-S3 generates a continuous $20\text{ MHz}$ square wave on `GPIO 15` using its internal hardware LEDC PWM timer. This clocks the internal timing circuits of the OV2640 sensor die.
2. **Camera Sensor Initialization (`SCCB`):** The ESP32 sends configuration commands over the **Serial Camera Control Bus (SCCB)** on `GPIO 4` (SIOD) and `GPIO 5` (SIOC). SCCB is an I2C-compatible protocol used to program the camera’s internal register bank:
   - Sets pixel format to `PIXFORMAT_JPEG` (hardware JPEG engine enabled on-chip).
   - Sets resolution to `FRAMESIZE_QVGA` ($320\times 240$ pixels).
   - Configures automatic exposure control (`AEC2`), automatic gain control (`AGC`), and white balance.
3. **8-bit Parallel Streaming (DVP):** When an image is captured, the OV2640 outputs compressed JPEG bytes across the 8 data lines (`Y2` through `Y9`) simultaneously.
4. **Hardware Handshaking:**
   - **`VSYNC` (Vertical Sync):** Pulses high to signal the start of a new frame.
   - **`HREF` (Horizontal Reference):** Remains high while a horizontal row of pixels is being transferred.
   - **`PCLK` (Pixel Clock):** Toggles on every byte. Each rising edge of `PCLK` latches 1 byte of image data into the ESP32.
5. **Zero-Copy Direct Memory Access (DMA):** The ESP32-S3 LCD/CAM peripheral reads the parallel pins directly via hardware DMA channels and writes the bytes straight into the PSRAM frame buffer. **The CPU is not involved in copying image pixels**, allowing it to maintain $32+\text{ FPS}$ effortlessly.

---

## 📡 4. How I2C Works & The VL53L5CX LiDAR Architecture

The **STMicroelectronics VL53L5CX** is an optical Time-of-Flight (ToF) multizone distance sensor. It projects invisible $940\text{ nm}$ infrared laser pulses through a diffractive optical element (DOE) across a wide $45^\circ$ Field of View and times the reflected photons returning to its $8\times 8$ Single Photon Avalanche Diode (SPAD) array.

```text
+------------------------------------+               +------------------------------------+
|       ESP32-S3 (I2C Master)        |               |       VL53L5CX (I2C Slave)         |
|                                    |               |                                    |
|   Hardware I2C Controller 0        |               |  7-bit Address: 0x29               |
|                                    |   SDA (21)    |                                    |
| • Serial Data Line (SDA) --------->| <-----------> | • Bi-directional Data (SDA)        |
| • Serial Clock Line (SCL) -------->| ------------> | • Clock Input (SCL, 400 kHz)       |
|   400 kHz Fast-Mode Clock          |   SCL (47)    |                                    |
+------------------------------------+               +------------------------------------+
```

### The I2C Protocol Mechanics:
1. **Clock Speed:** Runs at **$400\text{ kHz}$ Fast-Mode** over `GPIO 21` (SDA) and `GPIO 47` (SCL).
2. **Addressing:** The sensor operates as an I2C slave with 7-bit address **`0x29`** (8-bit write address `0x52`, read address `0x53`).
3. **The 86 KB ST Firmware Upload (Why Boot Takes 2–4 Seconds):**
   - The VL53L5CX sensor die does **not** contain on-chip flash memory to store its complex ranging firmware algorithms.
   - Every time the ESP32-S3 powers up or resets, the driver must push an **$86\text{ KB}$ firmware binary blob** over I2C into the sensor’s internal RAM.
   - At $400\text{ kHz}$ clock speed, uploading $86\text{ KB}$ of firmware takes approximately 2 to 3 seconds. The code includes retry loops and delay buffers to allow this upload to complete reliably before ranging begins.

### Hardware I2C Port Isolation (Why Dual I2C Controllers Matter):
The ESP32-S3 has two physical I2C hardware peripherals: `I2C_NUM_0` and `I2C_NUM_1`.
- **The Bug We Solved:** Initially, the camera driver defaulted to `I2C_NUM_0`, silently seizing the bus and disconnecting Arduino's `Wire` on pins 21/47, causing distance readings to collapse to `0 mm`.
- **The Solution:** We explicitly mapped the camera's SCCB control bus to `I2C_NUM_1`:
  ```cpp
  config.sccb_i2c_port = 1; // Camera SCCB on Port 1
  ```
  `Wire` remains dedicated to `I2C_NUM_0` on pins 21 and 47. Both buses run in hardware isolation without collisions or mutex stalls.

---

## ⚡ 5. Dual-Core Processing & FreeRTOS Concurrency

The firmware (`dual_camera_lidar.ino`) runs true symmetric multiprocessing (SMP) by assigning specific hardware tasks to each CPU core:

```text
CORE 0 (APP_CPU): Background ToF Worker           CORE 1 (PRO_CPU): Camera Capture & USB Stream
===========================================       =============================================
[Start Task: tofBackgroundWorker]                 [Main Arduino loop()]
         |                                                 |
         v                                                 v
Is VL53L5CX data ready?                           esp_camera_fb_get()  -->  Grab frame from PSRAM
         |                                                 |
         | (Yes)                                           v
Fetch 64-zone distance matrix (15 Hz)             Read latest g_closest_dist_mm (Atomic read)
         |                                                 |
         v                                                 v
Filter valid targets (10mm to 3500mm)             Assemble 6-byte header:
Find closest obstacle distance                             [4-byte JPEG len] [2-byte Distance mm]
         |                                                 |
         v                                                 v
Atomically update:                                Stream Header + Raw JPEG over Native USB CDC
g_closest_dist_mm = closest_dist;                          |
         |                                                 v
vTaskDelay(10ms)  --> Yield to RTOS               esp_camera_fb_return(fb)  -->  Release buffer
```

### Why This Architecture Prevents Lag:
* The camera capture loop on **Core 1** never waits for the LiDAR. If a frame finishes before the LiDAR completes its $15\text{ Hz}$ cycle, Core 1 simply attaches the most recent atomic distance reading from Core 0.
* Video maintains a steady **$32+\text{ FPS}$**, while LiDAR distance updates at its native **$15\text{ Hz}$**, delivering real-time responsiveness without stutter.

---

## 🔌 6. How Data is Transferred Over Wire (ESP32 $\rightarrow$ Laptop)

### Physical Interface: Native USB CDC
* The connection uses the ESP32-S3's native USB OTG interface wired to `GPIO 19` (D+) and `GPIO 20` (D-).
* It registers as a **USB CDC (Communications Device Class)** virtual serial port running at **$921,600\text{ baud}$**.
* Unlike older UART bridges (e.g. CH340 / CP2102) that are bottlenecked by hardware serial transceivers, Native USB CDC transfers data directly in full-speed USB packets ($64\text{ bytes}$ per bulk endpoint packet), achieving transfer rates up to $1.2\text{ MB/sec}$.

### Binary Packet Structure:

```text
+-----------------------+-----------------------+---------------------------------------+
|  JPEG LENGTH (Bytes)  | DISTANCE IN MM (Bytes)|         RAW JPEG IMAGE BYTES          |
|    Bytes 0 to 3       |      Bytes 4 to 5     |          Bytes 6 to (6 + Length)      |
|    uint32_t (LE)      |     uint16_t (LE)     |         0xFF 0xD8 ... 0xFF 0xD9       |
+-----------------------+-----------------------+---------------------------------------+
```

### PC-Side Reception Pipeline (`yolo8-code.py`):
1. **Packet Demuxing:** The Python script reads the $6\text{ byte}$ header using `struct.unpack("<IH", header)`.
2. **Buffer Flush Protection:** If `ser.in_waiting > 12000`, older frames in the Windows serial reception queue are purged so YOLO always processes the most recent live frame.
3. **Image Decoding:** The JPEG bytes are decompressed into an OpenCV BGR matrix via `cv2.imdecode`.
4. **YOLOv8n Neural Inference:** YOLOv8 detects objects (people, chairs, obstacles), computes bounding box horizontal centers (`[LEFT]`, `[CENTER]`, `[RIGHT]`), and displays the distance from the LiDAR on the top assistive HUD.

---

## 📶 7. Future Roadmap: Migrating from Wired to Fully Wireless

To transition Sensory-Pin into an untethered, self-contained wearable device, the following wireless architecture is planned:

```text
+-------------------------------------------------------------------------------+
|                      WIRELESS SENSORY-PIN ARCHITECTURE                        |
|                                                                               |
|   +-----------------------+                    +--------------------------+   |
|   |  Sensory-Pin Wearable |                    |   User Smartphone / PC   |   |
|   |                       |  High-Bandwidth    |                          |   |
|   | • OV2640 Camera       |  MJPEG / WebSocket | • YOLOv8 Edge Inference  |   |
|   | • VL53L5CX LiDAR      | -----------------> | • Audio Voice Navigation |   |
|   | • ESP32-S3 Dual-Core  |    (2.4 GHz Wi-Fi) | • Visual HUD             |   |
|   +-----------+-----------+                    +--------------------------+   |
|               |                                                               |
|               | Ultra-Low Latency ESP-NOW (<5ms)                              |
|               v                                                               |
|   +-----------------------+                                                   |
|   |   Haptic Belt / Glove |                                                   |
|   | • 3x3 ERM Motors      |  Tactile pulses indicating [LEFT], [CENTER],      |
|   | • ESP32-C3 Receiver   |  [RIGHT] direction and proximity severity         |
|   +-----------------------+                                                   |
+-------------------------------------------------------------------------------+
```

### 1. High-Speed Wi-Fi Video Streaming (Phase 1)
* The ESP32-S3 has built-in $802.11\text{ b/g/n}$ Wi-Fi.
* Instead of writing to USB CDC, Core 1 will run an asynchronous **WebSocket / MJPEG HTTP server**.
* The PC or mobile phone connects wirelessly to `ws://sensory-pin.local/stream`, receiving frames at $25-30\text{ FPS}$ with $<50\text{ ms}$ latency over local Wi-Fi.

### 2. ESP-NOW Tactile Feedback Network (Phase 2)
* For deaf-blind navigation, physical touch is essential.
* Using **ESP-NOW** (Espressif's connectionless protocol), the pin broadcasts directional threat packets (`[LEFT]`, `[CENTER]`, `[RIGHT]`, `distance_cm`) directly to a wearable haptic belt or sensory glove equipped with miniature vibration motors.
* **Latency is under $5\text{ ms}$** and requires no Wi-Fi router.

### 3. Bluetooth Low Energy (BLE 5.0) (Phase 3)
* Connects to a smartwatch or mobile app to transmit battery level, sensor health diagnostics, and custom user settings.

### 4. Portable Power Management Circuitry (Phase 4)
* **Battery:** Single-cell $3.7\text{ V}$ Lithium-Polymer (LiPo) battery ($1000\text{ mAh} - 1200\text{ mAh}$).
* **Charging & Protection:** TP4056 or BQ24075 charging IC with over-discharge and short-circuit protection via USB-C.
* **Voltage Regulation:** High-efficiency buck-boost regulator (e.g. TPS63020) supplying a clean, regulated $3.3\text{ V}$ rail at up to $1.5\text{ A}$ peak current to handle Wi-Fi transmission bursts without sensor brownouts.
* **Power-Saving Sleep Mode:** When the wearer is stationary, the VL53L5CX autonomous motion detector interrupts the ESP32 to enter light-sleep mode, extending battery life to $6-8\text{ hours}$.

---

## 🎯 8. Sensor Placement & Optical Alignment Engineering Guidelines

For optimal spatial accuracy and obstacle detection, follow these physical mounting rules:

1. **Co-Axial Alignment:** Mount the OV2640 camera lens and the VL53L5CX ToF sensor directly above/below each other within $15\text{ mm}$ center-to-center distance. This ensures the camera's visual center matches the LiDAR's center column (`Col 3.5`).
2. **Optical Aperture Clearance:** Never place standard transparent plastic, polycarbonate, or glass over the VL53L5CX without an optical gasket. Untreated plastic reflects the $940\text{ nm}$ laser internally into the SPAD receiver, blinding the sensor.
3. **Dead-Zone Buffer:** The sensor has a physical optical dead-zone below $2\text{ cm}$. In our software, readings under $3\text{ cm}$ trigger an immediate **`CRITICAL CONTACT (<3cm)`** alert so obstacles touching the pin are never ignored.

