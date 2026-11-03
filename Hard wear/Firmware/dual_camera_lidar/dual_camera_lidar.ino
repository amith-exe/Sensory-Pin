/*
  =============================================================================
  Sensory-Pin: Dual-Core Camera Streamer + VL53L5CX LiDAR / ToF Distance
  Hardware: Freenove ESP32-S3 WROOM (OV2640 + VL53L5CX on GPIO 21 & 47)
  Architecture:
    - Core 0: Reads VL53L5CX ToF sensor matrix and updates closest distance
    - Core 1: Captures OV2640 camera frames and streams over Serial
  Protocol: [4-byte length][2-byte distance in mm][raw JPEG bytes]
  Header size in Python listener: HEADER_SIZE = 6
  Baud Rate: 460800 baud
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
    s->set_gain_ctrl(s, 1);
  }
  return true;
}

// Background FreeRTOS task running on Core 0 for ToF ranging
void tofBackgroundWorker(void *pvParameters) {
  Wire.begin(I2C_SDA_PIN, I2C_SCL_PIN);
  Wire.setClock(400000);

  if (tof_sensor.begin()) {
    tof_sensor.setResolution(8 * 8);
    tof_sensor.setRangingFrequency(15);
    tof_sensor.startRanging();

    while (true) {
      if (tof_sensor.isDataReady() && tof_sensor.getRangingData(&tof_data)) {
        int16_t min_d = 9999;
        for (int i = 0; i < 64; i++) {
          int16_t d = tof_data.distance_mm[i];
          uint8_t stat = tof_data.target_status[i];
          if ((stat == 5 || stat == 6 || stat == 9 || stat == 0) && d > 30 && d < 3500) {
            if (d < min_d) min_d = d;
          }
        }
        if (min_d < 3500) {
          g_closest_dist_mm = (uint16_t)min_d;
        } else {
          g_closest_dist_mm = 0;
        }
      }
      vTaskDelay(pdMS_TO_TICKS(20)); // ~50Hz poll
    }
  } else {
    // If ToF is not connected, set distance to 0
    while (true) {
      g_closest_dist_mm = 0;
      vTaskDelay(pdMS_TO_TICKS(1000));
    }
  }
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);

  // 5 boot blinks
  for (int i = 0; i < 5; i++) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(100);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(100);
  }

  Serial.begin(SERIAL_BAUD);
  uint32_t wait_start = millis();
  while (!Serial && (millis() - wait_start < 2500)) {
    delay(10);
  }
  delay(300);

  if (!initCamera()) {
    while (true) {
      digitalWrite(STATUS_LED_PIN, HIGH); delay(150);
      digitalWrite(STATUS_LED_PIN, LOW);  delay(150);
    }
  }

  // Launch ToF sensor task pinned to Core 0 (leaving Core 1 for camera streaming)
  xTaskCreatePinnedToCore(
    tofBackgroundWorker,
    "ToF_Worker",
    10240,
    NULL,
    1,
    NULL,
    0
  );

  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(300);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(300);
    return;
  }

  // Protocol: [4 bytes length][2 bytes distance in mm][raw JPEG bytes]
  uint32_t len = fb->len;
  uint16_t dist = g_closest_dist_mm;

  Serial.write((uint8_t*)&len, 4);
  Serial.write((uint8_t*)&dist, 2);
  Serial.write(fb->buf, fb->len);

  esp_camera_fb_return(fb);

  static bool led = false;
  led = !led;
  digitalWrite(STATUS_LED_PIN, led);
}

