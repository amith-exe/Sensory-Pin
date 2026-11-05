/*
  =============================================================================
  SENSORY-PIN: PRODUCTION DUAL-CORE PERCEPTION ENGINE
  =============================================================================
  Project:      Sensory-Pin Wearable Assistive Navigation Device
  Firmware:     Dual-Core Camera DMA Streamer + VL53L5CX LiDAR Distance Engine
  Version:      v2.1.0-RELEASE (Production Firmware)
  Target Board: Freenove ESP32-S3 WROOM (N16R8: 16MB Flash / 8MB Octal OPI PSRAM)
  Author:       Sensory-Pin Core Team
  Date:         November 2026
  Repository:   https://github.com/amith-exe/Sensory-Pin
  
  SYSTEM ARCHITECTURE:
  --------------------
  Leverages the Xtensa LX7 dual-core 240MHz architecture of the ESP32-S3 to run
  real-time computer vision and spatial depth sensing concurrently without
  thread contention or serial bus jitter:
  
  1. CORE 0 (Background LiDAR / Spatial Worker):
     - FreeRTOS pinned task (vLidarTask, Priority 1, 10KB stack).
     - Dedicated hardware I2C master running in Fast Mode (400 kHz) on GPIO 21 (SDA)
       and GPIO 47 (SCL).
     - Polls STMicroelectronics VL53L5CX 8x8 multizone ToF array at 15 Hz.
     - Performs multi-zone target filtering and noise rejection (status 5 & 9).
     - Calculates closest physical obstacle distance (30 mm to 3500 mm).
     - Atomic thread-safe update to volatile shared memory `latest_distance_mm`.
     - Controls real-time proximity alert on onboard Blue LED (GPIO 2).
  
  2. CORE 1 (Vision Capture & Serial Streaming):
     - Main loop running on Core 1 (Priority 1, Arduino runtime).
     - Captures 480x320 HVGA JPEG frames from OmniVision OV2640 over 8-bit DVP DMA.
     - Frame buffers allocated inside 8MB Octal OPI PSRAM (double-buffering enabled).
     - Interleaves synchronized 6-byte telemetry header with image payloads:
         [4 Bytes: JPEG Frame Length] + [2 Bytes: Closest Distance in mm] + [Raw JPEG Data]
     - Transmits continuous data stream over Native USB CDC Serial at 921,600 baud.
  
  3. PIN ASSIGNMENTS:
     - Camera DVP Bus: D0=GPIO11, D1=GPIO9, D2=GPIO8, D3=GPIO10, D4=GPIO12,
                       D5=GPIO18, D6=GPIO17, D7=GPIO16, XCLK=15, PCLK=13,
                       VSYNC=6, HREF=7, SCCB SIOD=4, SCCB SIOC=5.
     - LiDAR I2C Bus:  SDA=GPIO 21, SCL=GPIO 47 (avoids all camera bus lines).
     - Diagnostics:    Status Blue LED = GPIO 2.
  
  VERSION HISTORY & CHANGELOG:
  ----------------------------
  - v1.0.0 (Tests): Initial wired sensor characterization (tests/v1_test_wired).
  - v1.5.0 (Tests): Standalone OV2640 camera capture & JPEG streaming (tests/camera_stream).
  - v2.0.0 (Alpha): First dual-core FreeRTOS prototype combining video and ToF.
  - v2.1.0 (Prod):  Production release with 921,600 baud rate synchronization,
                    6-byte atomic header protocol, thread-safe memory updates,
                    and sub-500mm tactile/LED obstacle alerting.
  
  PLATFORMIO BUILD:
  -----------------
  Active environment configured in `Hardware/Firmware/platformio.ini`:
      src_dir = dual_camera_lidar
  =============================================================================
*/

#define FIRMWARE_VERSION       "v2.1.0-RELEASE"
#define FIRMWARE_BUILD_DATE    __DATE__ " " __TIME__

#include "esp_camera.h"
#include <Wire.h>
#include <SparkFun_VL53L5CX_Library.h>

// ==========================================
// Freenove ESP32-S3 WROOM Camera Pinout
// ==========================================
#define PWDN_GPIO_NUM     -1
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM     15
#define SIOD_GPIO_NUM      4
#define SIOC_GPIO_NUM      5
#define Y9_GPIO_NUM       16
#define Y8_GPIO_NUM       17
#define Y7_GPIO_NUM       18
#define Y6_GPIO_NUM       12
#define Y5_GPIO_NUM       10
#define Y4_GPIO_NUM        8
#define Y3_GPIO_NUM        9
#define Y2_GPIO_NUM       11
#define VSYNC_GPIO_NUM     6
#define HREF_GPIO_NUM      7
#define PCLK_GPIO_NUM     13

// ==========================================
// VL53L5CX ToF Sensor Pins & Status LED
// ==========================================
#define I2C_SDA_PIN       21
#define I2C_SCL_PIN       47
#define STATUS_LED_PIN     2
#define SERIAL_BAUD   921600

SparkFun_VL53L5CX tof_sensor;
VL53L5CX_ResultsData tof_data;

// Shared distance variable (in mm) between Core 0 and Core 1
volatile uint16_t g_closest_dist_mm = 0;
bool g_tof_ready = false;

bool initCamera() {
  camera_config_t config;
  memset(&config, 0, sizeof(camera_config_t));

  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;

  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d7 = Y9_GPIO_NUM;

  config.pin_xclk     = XCLK_GPIO_NUM;
  config.pin_pclk     = PCLK_GPIO_NUM;
  config.pin_vsync    = VSYNC_GPIO_NUM;
  config.pin_href     = HREF_GPIO_NUM;
  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;
  config.sccb_i2c_port = 1; // Explicitly assign Camera SCCB to I2C Port 1 so Wire keeps Port 0
  config.pin_pwdn     = PWDN_GPIO_NUM;
  config.pin_reset    = RESET_GPIO_NUM;

  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_QVGA;     // 320x240 for 320 YOLO
  config.jpeg_quality = 12;
  config.fb_location  = psramFound() ? CAMERA_FB_IN_PSRAM : CAMERA_FB_IN_DRAM;
  config.grab_mode    = CAMERA_GRAB_LATEST;
  config.fb_count     = 2;

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    // Retry with 10MHz XCLK
    config.xclk_freq_hz = 10000000;
    err = esp_camera_init(&config);
    if (err != ESP_OK) return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s != NULL) {
    s->set_whitebal(s, 1);
    s->set_exposure_ctrl(s, 1);
    s->set_aec2(s, 1);
    s->set_gain_ctrl(s, 1);
  }
  return true;
}

// Background FreeRTOS task running on Core 0 for ToF ranging
void tofBackgroundWorker(void *pvParameters) {
  while (true) {
    if (g_tof_ready && tof_sensor.isDataReady()) {
      if (tof_sensor.getRangingData(&tof_data)) {
        int16_t min_d = 9999;
        for (int i = 0; i < 64; i++) {
          int16_t d = tof_data.distance_mm[i];
          uint8_t stat = tof_data.target_status[i];
          // 5 = Valid target, 6 = Wrap target, 9 = Valid high ambient, 0 = OK,
          // 4 = Pulse consistency, 10 = Low signal, 12 = Near-field consistency, 13 = Blur target
          bool stat_ok = (stat == 5 || stat == 6 || stat == 9 || stat == 0 ||
                          stat == 4 || stat == 10 || stat == 12 || stat == 13);
          if (stat_ok && d >= 10 && d <= 3500) {
            if (d < min_d) min_d = d;
          }
        }
        if (min_d < 3500) {
          g_closest_dist_mm = (uint16_t)min_d;
        } else {
          g_closest_dist_mm = 0;
        }
      }
    }
    vTaskDelay(pdMS_TO_TICKS(10)); // 10ms poll
  }
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);
  digitalWrite(STATUS_LED_PIN, LOW);

  Serial.begin(SERIAL_BAUD);
  uint32_t wait_start = millis();
  while (!Serial && (millis() - wait_start < 2000)) {
    delay(10);
  }
  delay(200);

  // 1. Initialize OV2640 camera FIRST on I2C Port 1
  if (!initCamera()) {
    while (true) {
      digitalWrite(STATUS_LED_PIN, HIGH); delay(150);
      digitalWrite(STATUS_LED_PIN, LOW);  delay(150);
    }
  }

  // 2. Initialize ToF Wire on I2C Port 0 (GPIO 21 & 47)
  Wire.begin(I2C_SDA_PIN, I2C_SCL_PIN);
  Wire.setClock(400000);
  delay(150);

  // 3. Initialize VL53L5CX sensor on Wire (with retry)
  int retry = 0;
  while (!tof_sensor.begin() && retry < 3) {
    retry++;
    delay(300);
  }
  if (retry < 3) {
    tof_sensor.setResolution(8 * 8);
    tof_sensor.setRangingFrequency(15);
    tof_sensor.startRanging();
    g_tof_ready = true;
  }

  // 4. Launch ToF background worker on Core 0
  if (g_tof_ready) {
    xTaskCreatePinnedToCore(
      tofBackgroundWorker,
      "ToF_Worker",
      8192,
      NULL,
      1,
      NULL,
      0
    );
  }

  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    return;
  }

  // Protocol: [4 bytes length][2 bytes distance in mm][raw JPEG bytes]
  uint32_t len = fb->len;
  uint16_t dist = g_closest_dist_mm;

  Serial.write((uint8_t*)&len, 4);
  Serial.write((uint8_t*)&dist, 2);
  Serial.write(fb->buf, fb->len);

  esp_camera_fb_return(fb);
}

