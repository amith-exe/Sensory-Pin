/*
 * Sensory-Pin — Project Haptic Vibration Patterns Test Sketch
 * Board: Freenove ESP32-S3 WROOM (Arduino ESP32 Core 3.x)
 * Module: Probots PWM Vibration Motor Module (coin ERM + onboard MOSFET driver)
 *
 * Wiring:
 *   - Module IN  -> GPIO14
 *   - Module VCC -> 5V
 *   - Module GND -> GND
 *
 * Pin Safety Notes:
 *   - Camera pins (GPIO4-13, GPIO15-18) are reserved for the camera/LiDAR sketch.
 *   - Boot-strapping pins (GPIO0, GPIO3, GPIO45, GPIO46) are avoided.
 *   - Uses Arduino ESP32 Core 3.x LEDC API: ledcAttach() and ledcWrite().
 */

// --- Pin & PWM Configuration ---
#define MOTOR_PIN               14
#define PWM_FREQ_HZ             1000   // 1 kHz PWM frequency
#define PWM_RES_BITS            8      // 8-bit resolution (0 - 255)
#define SERIAL_BAUD             115200

// --- Intensity (Duty Cycle) Levels (0 - 255) ---
#define DUTY_OFF                0
#define DUTY_GENTLE             95     // Subtle tick (Go Straight / Clear)
#define DUTY_MEDIUM             150    // Navigation Turn Left
#define DUTY_CAUTION            185    // Caution Obstacle (50-100 cm)
#define DUTY_STRONG             190    // Navigation Turn Right
#define DUTY_CALL_LOW           160    // Incoming Call first beat
#define DUTY_MAX                255    // Danger Obstacle (<50 cm) / Urgent

// --- Pause Between Patterns & Cycles ---
#define INTER_PATTERN_PAUSE_MS  1500
#define CYCLE_PAUSE_MS          3000

void setMotorDuty(uint8_t duty) {
  ledcWrite(MOTOR_PIN, duty);
}

void pulse(uint8_t duty, unsigned long onMs, unsigned long offMs) {
  setMotorDuty(duty);
  delay(onMs);
  setMotorDuty(DUTY_OFF);
  if (offMs > 0) {
    delay(offMs);
  }
}

// Pattern 1: Go Straight / Safe Path (Gentle intensity, 1 brief tick)
void pattern1_SafeStraightTick() {
  Serial.println("\n[Pattern 1] Go Straight / Safe Tick (Duty: 95, 1x 120ms)");
  pulse(DUTY_GENTLE, 120, 0);
}

// Pattern 2: Turn Left (Medium intensity, 2 crisp short taps)
void pattern2_TurnLeft() {
  Serial.println("\n[Pattern 2] Turn Left (Duty: 150, 2x short taps)");
  pulse(DUTY_MEDIUM, 120, 120);
  pulse(DUTY_MEDIUM, 120, 0);
}

// Pattern 3: Turn Right (Medium-High intensity, 1 steady long pulse)
void pattern3_TurnRight() {
  Serial.println("\n[Pattern 3] Turn Right (Duty: 190, 1x 450ms steady pulse)");
  pulse(DUTY_STRONG, 450, 0);
}

// Pattern 4: Caution Obstacle 50-100cm (Double-beat warning)
void pattern4_CautionObstacle() {
  Serial.println("\n[Pattern 4] Caution Obstacle 50-100cm (Duty: 185, 2x 200ms)");
  pulse(DUTY_CAUTION, 200, 150);
  pulse(DUTY_CAUTION, 200, 0);
}

// Pattern 5: Danger Obstacle <50cm (Max intensity rapid urgent bursts)
void pattern5_DangerObstacle() {
  Serial.println("\n[Pattern 5] Danger Obstacle <50cm (Duty: 255, 4x rapid bursts)");
  for (int i = 0; i < 4; i++) {
    pulse(DUTY_MAX, 100, (i < 3) ? 80 : 0);
  }
}

// Pattern 6: Incoming Call Alert (Ringing dual-intensity rhythm)
void pattern6_IncomingCall() {
  Serial.println("\n[Pattern 6] Incoming Call Alert (Duty: 160 -> 255 ring cadence)");
  for (int ring = 0; ring < 2; ring++) {
    pulse(DUTY_CALL_LOW, 220, 100);
    pulse(DUTY_MAX, 320, (ring == 0) ? 350 : 0);
  }
}

// Pattern 7: Arrived / Confirmation (Chime + smooth fade-out)
void pattern7_ArrivedFadeOut() {
  Serial.println("\n[Pattern 7] Destination Arrived (Duty: 200 tap + 255->90 fade)");
  pulse(200, 140, 100);
  for (int duty = DUTY_MAX; duty >= 90; duty -= 5) {
    setMotorDuty((uint8_t)duty);
    delay(20);
  }
  setMotorDuty(DUTY_OFF);
}

void setup() {
  Serial.begin(SERIAL_BAUD);
  delay(500);

  Serial.println("====================================================");
  Serial.println("Sensory-Pin: Project Haptic Vibration Patterns Test");
  Serial.print("Pin: GPIO");
  Serial.print(MOTOR_PIN);
  Serial.print(" | Freq: ");
  Serial.print(PWM_FREQ_HZ);
  Serial.print(" Hz | Res: ");
  Serial.print(PWM_RES_BITS);
  Serial.println("-bit");
  Serial.println("====================================================");

  if (!ledcAttach(MOTOR_PIN, PWM_FREQ_HZ, PWM_RES_BITS)) {
    Serial.println("ERROR: ledcAttach failed!");
    while (true) {
      delay(1000);
    }
  }
  setMotorDuty(DUTY_OFF);
}

void loop() {
  pattern1_SafeStraightTick();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern2_TurnLeft();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern3_TurnRight();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern4_CautionObstacle();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern5_DangerObstacle();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern6_IncomingCall();
  delay(INTER_PATTERN_PAUSE_MS);

  pattern7_ArrivedFadeOut();

  Serial.println("\nAll 7 patterns complete. Pausing 3 seconds before next cycle...");
  setMotorDuty(DUTY_OFF);
  delay(CYCLE_PAUSE_MS);
}
