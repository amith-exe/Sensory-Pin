/*
  ESP32-S3 camera -> Serial/UART streamer
  Protocol: [4-byte little-endian length][raw JPEG bytes], repeated forever.
  No marker, no trailing newline - purely length-prefixed.
  Must match the Python script exactly.

  IMPORTANT: no Serial.print/println anywhere in this file once streaming
  starts - any stray text byte corrupts the binary frame stream on the
  same port. Failures are signaled via the onboard LED blinking instead.
*/

#include "esp_camera.h"

// ---- Freenove ESP32-S3 WROOM camera pins ----
#define PWDN_GPIO_NUM     -1
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM     15
#define SIOD_GPIO_NUM      4
#define SIOC_GPIO_NUM      5
#define Y2_GPIO_NUM       11
#define Y3_GPIO_NUM        9
#define Y4_GPIO_NUM        8
#define Y5_GPIO_NUM       10
#define Y6_GPIO_NUM       12
#define Y7_GPIO_NUM       18
#define Y8_GPIO_NUM       17
#define Y9_GPIO_NUM       16
#define VSYNC_GPIO_NUM     6
#define HREF_GPIO_NUM      7
#define PCLK_GPIO_NUM     13

#define STATUS_LED_PIN     2   // onboard LED, used only for error/heartbeat blinking

bool initCamera() {
  camera_config_t config = {};
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;

  config.pin_d0 = Y2_GPIO_NUM; config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM; config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM; config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM; config.pin_d7 = Y9_GPIO_NUM;

  config.pin_xclk  = XCLK_GPIO_NUM;
  config.pin_pclk  = PCLK_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM;
  config.pin_href  = HREF_GPIO_NUM;

  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;

  config.pin_pwdn  = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;

  config.xclk_freq_hz = 20000000;   // 20MHz is the safe default
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_QVGA;  // 320x240
  config.jpeg_quality = 14;
  config.fb_location  = CAMERA_FB_IN_PSRAM;
  config.grab_mode    = CAMERA_GRAB_LATEST;

  if (psramFound()) {
    config.fb_count = 2;
  } else {
    config.fb_count = 1;
  }

  if (esp_camera_init(&config) != ESP_OK) {
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  s->set_contrast(s, 1);
  s->set_brightness(s, 0);

  return true;
}

void blinkError() {
  while (true) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(150);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(150);
  }
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);

  // proof-of-life blink before anything else
  for (int i = 0; i < 5; i++) {
    digitalWrite(STATUS_LED_PIN, HIGH); delay(100);
    digitalWrite(STATUS_LED_PIN, LOW);  delay(100);
  }

  Serial.begin(460800);
  delay(200);

  if (!initCamera()) {
    blinkError();
  }
}

void loop() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    digitalWrite(STATUS_LED_PIN, HIGH);
    delay(400);
    digitalWrite(STATUS_LED_PIN, LOW);
    delay(400);
    return;
  }

  uint32_t len = fb->len;

  Serial.write((uint8_t*)&len, 4);   // 4-byte little-endian length header
  Serial.write(fb->buf, fb->len);    // raw JPEG bytes, nothing else

  esp_camera_fb_return(fb);

  digitalWrite(STATUS_LED_PIN, HIGH);
  delay(5);
  digitalWrite(STATUS_LED_PIN, LOW);
}