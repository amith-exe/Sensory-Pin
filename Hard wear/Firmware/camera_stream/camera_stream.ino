/*
  =============================================================================
  SENSORY-PIN: SINGLE-CORE CAMERA STREAMER (CAMERA ONLY)
  =============================================================================
  File:         camera_stream.ino
  Board:        Freenove ESP32-S3 WROOM (16MB Flash / 8MB Octal PSRAM)
  Sensor:       OmniVision OV2640 Camera Module (GPIOs 4-18)
  Baud Rate:    921600 baud (high-throughput serial for 30+ FPS)
  
  WHAT THIS CODE DOES:
  --------------------
  1. Initializes the OV2640 camera in QVGA resolution (320x240 pixels)
     stored in the high-speed 8MB PSRAM with double-buffering.
  2. Runs exclusively on Core 1 in a dedicated loop, capturing raw JPEG frames.
  3. Sends frames over USB Serial using a lightweight 4-byte header:
       [4 Bytes: Little-Endian Frame Length in Bytes] + [Raw JPEG Image Data]
  4. Stream is consumed by PC Python listener (PC-test/yolo8-code.py)
     which decodes the JPEG, runs YOLOv8 Nano object detection, and renders
     bounding boxes with real-time frame rates (~30+ FPS).

  WHEN TO USE THIS CODE:
  ----------------------
  - Use when testing or running the camera alone (without the ToF LiDAR).
  - Maximizes camera frame rate by dedicating 100% of ESP32 CPU cycles to
    frame capture and DMA transmission.

  HOW TO ACTIVATE IN PLATFORMIO:
  -----------------------------
  In platformio.ini:
      [platformio]
      src_dir = camera_stream
  =============================================================================
*/

#include "esp_camera.h"
#include "esp_err.h"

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

#define STATUS_LED_PIN     2
#define SERIAL_BAUD   921600

esp_err_t initCamera(uint32_t xclk_hz) {
  camera_config_t config;
  memset(&config, 0, sizeof(camera_config_t));

  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;

  // 8-bit camera data pins
  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d7 = Y9_GPIO_NUM;

  // Clock & Sync pins
  config.pin_xclk     = XCLK_GPIO_NUM;
  config.pin_pclk     = PCLK_GPIO_NUM;
  config.pin_vsync    = VSYNC_GPIO_NUM;
  config.pin_href     = HREF_GPIO_NUM;
  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn     = PWDN_GPIO_NUM;
  config.pin_reset    = RESET_GPIO_NUM;

  config.xclk_freq_hz = xclk_hz;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_QVGA;     // 320x240
  config.jpeg_quality = 12;

  if (psramFound()) {
    config.fb_location = CAMERA_FB_IN_PSRAM;
    config.fb_count    = 2;
    config.grab_mode   = CAMERA_GRAB_LATEST;
  } else {
    config.fb_location = CAMERA_FB_IN_DRAM;
    config.fb_count    = 1;
    config.grab_mode   = CAMERA_GRAB_WHEN_EMPTY;
    config.jpeg_quality = 15;
  }

  esp_err_t err = esp_camera_init(&config);
  return err;
}

void blinkError() {
  while (true) {
    digitalWrite(STATUS_LED_PIN, HIGH);
    delay(150);
    digitalWrite(STATUS_LED_PIN, LOW);
    delay(150);
  }
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);
  digitalWrite(STATUS_LED_PIN, LOW);

  Serial.begin(SERIAL_BAUD);
  uint32_t t0 = millis();
  while (!Serial && (millis() - t0 < 2000)) {
    delay(10);
  }
  delay(200);

  Serial.println("\n[DIAGNOSTIC] Booting ESP32-S3 Camera Streamer...");
  Serial.printf("[DIAGNOSTIC] PSRAM Found: %s | Size: %d KB\n",
                psramFound() ? "YES" : "NO", ESP.getPsramSize() / 1024);

  // Try 20 MHz first
  esp_err_t err = initCamera(20000000);
  if (err != ESP_OK) {
    Serial.printf("[WARN] Init at 20MHz failed (0x%x). Retrying at 10MHz...\n", err);
    delay(200);
    err = initCamera(10000000);
  }

  if (err != ESP_OK) {
    Serial.printf("[FATAL] Camera init failed with error: 0x%x (%s)\n", err, esp_err_to_name(err));
    if (err == ESP_ERR_NOT_FOUND) {
      Serial.println("[HINT] Sensor not detected. Check camera ribbon cable seating in connector!");
    }
    blinkError();
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s != NULL) {
    s->set_whitebal(s, 1);
    s->set_exposure_ctrl(s, 1);
    s->set_aec2(s, 1);
    s->set_gain_ctrl(s, 1);
  }

  Serial.println("[SUCCESS] Camera initialized! Streaming frames at 921600 baud...");
  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    return;
  }

  uint32_t len = fb->len;
  Serial.write((uint8_t*)&len, 4);
  Serial.write(fb->buf, fb->len);

  esp_camera_fb_return(fb);
}
