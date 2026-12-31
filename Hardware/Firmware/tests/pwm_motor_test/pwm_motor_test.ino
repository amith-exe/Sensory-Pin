/*
 * Sensory-Pin — PWM Vibration Motor Module Test Sketch
 * Board: Freenove ESP32-S3 WROOM (Arduino ESP32 Core 3.x)
 * Module: Probots PWM Vibration Motor Module (coin ERM + onboard MOSFET driver)
 *
 * Wiring:
 *   - Module IN  -> GPIO14
 *   - Module VCC -> 5V
 *   - Module GND -> GND
 *
 * Pin Safety Notes:
 *   - Camera pins (GPIO4-13, GPIO15-18) are reserved for another sketch.
 *   - Boot-strapping pins (GPIO0, GPIO3, GPIO45, GPIO46) are avoided.
 *   - Uses Arduino ESP32 Core 3.x LEDC API: ledcAttach() and ledcWrite().
 */

// --- Pin & PWM Configuration ---
#define MOTOR_PIN             14
#define PWM_FREQ_HZ           1000   // 1 kHz PWM frequency
#define PWM_RES_BITS          8      // 8-bit resolution (0 - 255)
#define SERIAL_BAUD           115200

// --- Duty Cycle Constants ---
#define DUTY_OFF              0
#define DUTY_MAX              255
#define RAMP_STEP             5
#define MIN_START_DUTY_INIT   0
#define MIN_START_STEP        5

// --- Timing Constants (ms) ---
#define FULL_POWER_ON_MS      2000
#define FULL_POWER_OFF_MS     1000
#define RAMP_STEP_DELAY_MS    40
#define MIN_START_HOLD_MS     500
#define SHORT_PULSE_ON_MS     150
#define SHORT_PULSE_OFF_MS    150
#define LONG_PULSE_ON_MS      600
#define PATTERN_PAUSE_MS      1000
#define CYCLE_PAUSE_MS        3000

void setMotorDuty(uint8_t duty) {
  ledcWrite(MOTOR_PIN, duty);
}

void runFullPowerTest() {
  Serial.println("\n[Test 1] Full-Power Test (duty 255 for 2s, off for 1s)");
  setMotorDuty(DUTY_MAX);
  delay(FULL_POWER_ON_MS);
  setMotorDuty(DUTY_OFF);
  delay(FULL_POWER_OFF_MS);
}

void runRampTest() {
  Serial.println("\n[Test 2] Ramp Test (0 -> 255 -> 0, step 5, 40ms/step)");
  for (int duty = DUTY_OFF; duty <= DUTY_MAX; duty += RAMP_STEP) {
    setMotorDuty((uint8_t)duty);
    delay(RAMP_STEP_DELAY_MS);
  }
  for (int duty = DUTY_MAX; duty >= DUTY_OFF; duty -= RAMP_STEP) {
    setMotorDuty((uint8_t)duty);
    delay(RAMP_STEP_DELAY_MS);
  }
  setMotorDuty(DUTY_OFF);
}

void runMinimumStartDutyTest() {
  Serial.println("\n[Test 3] Minimum-Start-Duty Test (0 -> 255, 500ms hold per step)");
  for (int duty = MIN_START_DUTY_INIT; duty <= DUTY_MAX; duty += MIN_START_STEP) {
    Serial.print("  Duty: ");
    Serial.println(duty);
    setMotorDuty((uint8_t)duty);
    delay(MIN_START_HOLD_MS);
  }
  setMotorDuty(DUTY_OFF);
  delay(FULL_POWER_OFF_MS);
}

void runPatternTest() {
  Serial.println("\n[Test 4] Pattern Test (3x 150ms short pulses + 1x 600ms long pulse)");

  // Three short pulses: 150ms on, 150ms off
  for (int i = 0; i < 3; i++) {
    setMotorDuty(DUTY_MAX);
    delay(SHORT_PULSE_ON_MS);
    setMotorDuty(DUTY_OFF);
    delay(SHORT_PULSE_OFF_MS);
  }

  // One long pulse: 600ms on, then off and pause
  setMotorDuty(DUTY_MAX);
  delay(LONG_PULSE_ON_MS);
  setMotorDuty(DUTY_OFF);
  delay(PATTERN_PAUSE_MS);
}

void setup() {
  Serial.begin(SERIAL_BAUD);
  delay(500);

  Serial.println("==========================================");
  Serial.println("Sensory-Pin: PWM Vibration Motor Test");
  Serial.print("Pin: GPIO");
  Serial.print(MOTOR_PIN);
  Serial.print(" | Freq: ");
  Serial.print(PWM_FREQ_HZ);
  Serial.print(" Hz | Res: ");
  Serial.print(PWM_RES_BITS);
  Serial.println("-bit");
  Serial.println("==========================================");

  // Arduino ESP32 Core 3.x: attaches pin directly with frequency and resolution
  if (!ledcAttach(MOTOR_PIN, PWM_FREQ_HZ, PWM_RES_BITS)) {
    Serial.println("ERROR: ledcAttach failed!");
    while (true) {
      delay(1000);
    }
  }
  setMotorDuty(DUTY_OFF);
}

void loop() {
  runFullPowerTest();
  runRampTest();
  runMinimumStartDutyTest();
  runPatternTest();

  Serial.println("\nCycle complete. Pausing 3 seconds before repeating...");
  setMotorDuty(DUTY_OFF);
  delay(CYCLE_PAUSE_MS);
}
