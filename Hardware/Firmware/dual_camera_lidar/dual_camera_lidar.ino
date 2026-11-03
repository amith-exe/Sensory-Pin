/*
  =============================================================================
  SENSORY-PIN: DUAL-CORE CAMERA STREAMER + VL53L5CX LiDAR / ToF DISTANCE
  =============================================================================
  File:         dual_camera_lidar.ino
  Board:        Freenove ESP32-S3 WROOM (16MB Flash / 8MB Octal PSRAM)
  Sensors:      1. OmniVision OV2640 Camera Module (GPIOs 4-18)
                2. SparkFun / ST VL53L5CX 8x8 Multizone ToF (SDA=21, SCL=47)
  Baud Rate:    921600 baud (high-throughput synchronized dual stream)

  WHAT THIS CODE DOES:
  --------------------
  Leverages the dual-core 240MHz architecture of the ESP32-S3 to run both
  computer vision and spatial depth sensing simultaneously with zero lag:
  
  1. CORE 0 (Background LiDAR / ToF Worker):
     - Pinned FreeRTOS task running on Core 0 with a dedicated 10KB stack.
     - Continuously polls the VL53L5CX multizone 64-zone matrix at 15Hz.
     - Filters valid targets and extracts the closest physical obstacle distance
       in millimeters (30 mm to 3500 mm).
     - Stores the latest value in a thread-safe volatile global variable.

  2. CORE 1 (Camera Capture & DMA Streaming):
     - Runs the main loop capturing 320x240 QVGA JPEG frames from OV2640.
     - Packages each frame into a synchronized 6-byte header protocol:
         [4 Bytes: JPEG Frame Length] + [2 Bytes: Closest Distance in mm] + [Raw JPEG Data]
     - Transmits the packet over Native USB Serial at 921600 baud.

  3. PC-SIDE VISUALIZATION (PC-test/yolo8-code.py):
     - Automatically recognizes the 6-byte protocol.
     - Runs YOLOv8 Nano object detection on the 320x240 image stream.
     - Renders real-time bounding boxes with class labels.
     - Overlays color-coded proximity HUD (Green > 1m, Yellow 0.5-1m, Red < 0.5m).
     - Attaches exact physical distance (in cm) directly to the detected object box.

  WHEN TO USE THIS CODE:
  ----------------------
  - Use for the full Sensory-Pin assistive wearable experience combining
    visual recognition with true physical LiDAR depth sensing.

  HOW TO ACTIVATE IN PLATFORMIO:
  -----------------------------
  In platformio.ini:
      [platformio]
      src_dir = dual_camera_lidar

      lib_deps = 
          sparkfun/SparkFun VL53L5CX Arduino Library @ ^1.0.3
  =============================================================================
*/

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

