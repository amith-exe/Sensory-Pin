/*
  =============================================================================
  Sensory-Pin: ESP32-S3 Camera Streamer for PC YOLO Object Detection
  Hardware: Freenove ESP32-S3 WROOM (OV2640 Camera attached)
  Protocol: [4-byte uint32 little-endian length][raw JPEG bytes]
  Baud Rate: 460800 baud (matches Python listener)
  =============================================================================
*/

#include "esp_camera.h"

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
// Board & Communication Settings
// ==========================================
#define STATUS_LED_PIN     2       // Onboard blue status LED
#define SERIAL_BAUD   460800       // Must match BAUD in yolo8-code.py

bool initCamera() {
  camera_config_t config;
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;

  // Parallel 8-bit camera data pins
  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d7 = Y9_GPIO_NUM;

  // Control and clock pins
  config.pin_xclk     = XCLK_GPIO_NUM;
  config.pin_pclk     = PCLK_GPIO_NUM;
  config.pin_vsync    = VSYNC_GPIO_NUM;
  config.pin_href     = HREF_GPIO_NUM;
  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn     = PWDN_GPIO_NUM;
  config.pin_reset    = RESET_GPIO_NUM;

  // 20MHz XCLK for stable high-speed transfer
  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  
  // Resolution: QVGA (320x240) - Matches YOLO 320 input size for max FPS
  config.frame_size   = FRAMESIZE_QVGA;
  config.jpeg_quality = 12;             // 10-15 is optimal balance of quality and frame rate
  config.fb_location  = CAMERA_FB_IN_PSRAM; // Store framebuffers in 8MB PSRAM
  config.grab_mode    = CAMERA_GRAB_LATEST;
  config.fb_count     = 2;              // Double buffering for smooth streaming

  // Initialize camera driver
  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    return false;
  }

  // Adjust sensor settings for best image clarity
  sensor_t *s = esp_camera_sensor_get();
  if (s != NULL) {
    s->set_whitebal(s, 1);       // Auto white balance
    s->set_exposure_ctrl(s, 1);  // Auto exposure
    s->set_aec2(s, 1);           // Automatic exposure correction
    s->set_gain_ctrl(s, 1);      // Auto gain
    s->set_lenc(s, 1);           // Lens correction
    s->set_bpc(s, 1);            // Black pixel correction
    s->set_wpc(s, 1);            // White pixel correction
  }

  return true;
}

// Rapid blinking on camera initialization failure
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

  // 5 boot blinks indicating microcontroller started
  for (int i = 0; i < 5; i++) {
    digitalWrite(STATUS_LED_PIN, HIGH);
    delay(100);
    digitalWrite(STATUS_LED_PIN, LOW);
    delay(100);
  }

  // Start USB serial communication
  Serial.begin(SERIAL_BAUD);
  
  // Wait briefly for USB CDC connection
  uint32_t wait_start = millis();
  while (!Serial && (millis() - wait_start < 2500)) {
    delay(10);
  }
  delay(300);

  // Initialize camera
  if (!initCamera()) {
    blinkError();
  }

  // Solid LED indicating camera is ready
  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  // Capture latest frame from camera
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    digitalWrite(STATUS_LED_PIN, HIGH);
    delay(300);
    digitalWrite(STATUS_LED_PIN, LOW);
    delay(300);
    return;
  }

  // Send binary protocol: [4-byte uint32 length][raw JPEG bytes]
  uint32_t len = fb->len;
  Serial.write((uint8_t*)&len, 4);
  Serial.write(fb->buf, fb->len);

  // Return framebuffer to driver pool
  esp_camera_fb_return(fb);

  // Toggle LED to indicate active frame streaming
  static bool led_state = false;
  led_state = !led_state;
  digitalWrite(STATUS_LED_PIN, led_state);
}
