/*
  =============================================================================
  SENSORY-PIN: STANDALONE VL53L5CX LiDAR RANGE & SPATIAL TEST FIRMWARE
  =============================================================================
  Target:      Freenove ESP32-S3 WROOM (16MB Flash, 8MB PSRAM)
  Sensor:      STMicroelectronics VL53L5CX 8x8 Multizone Time-of-Flight
  Pins:        SDA = GPIO 21, SCL = GPIO 47, STATUS LED = GPIO 2
  Baud Rate:   921600 baud (Supports high-speed streaming & Arduino Serial Monitor)
  
  WHAT THIS FIRMWARE DOES:
  ------------------------
  1. I2C Bus Diagnostics & Scanner:
     - Scans I2C bus on GPIO 21 & 47 at boot to verify sensor hardware detection.
     - Reports exact I2C address (0x29).
  2. Sensor Initialization:
     - Uploads VL53L5CX ST firmware blob (~86 KB) over 400kHz I2C.
     - Configures 8x8 multizone resolution (64 independent distance zones).
     - Sets 15 Hz continuous ranging frequency.
  3. Range & Spatial Testing:
     - Measures distance in millimeters across all 64 zones (30 mm to 3500 mm).
     - Tracks all-time MINIMUM and MAXIMUM observed distances (Range Envelope).
     - Identifies closest foreground obstacle and calculates sub-pixel centroid.
     - Maps direction: LEFT, CENTER, RIGHT | TOP, MID, BOTTOM.
     - Calculates cluster size (number of zones detecting the object).
  4. Real-time Output:
     - Formatted 8x8 ASCII Heatmap table printed to Serial every 15 frames (~1 sec).
     - Real-time single-line telemetry printed every frame.
     - Binary packet (magic 0xAA 0x55) streamed for PC-test/lidar_visualizer.py.
  =============================================================================
*/

#include <Wire.h>
#include <SparkFun_VL53L5CX_Library.h>
#include <math.h>

#define I2C_SDA_PIN       21
#define I2C_SCL_PIN       47
#define STATUS_LED_PIN     2
#define SERIAL_BAUD   921600

#define MIN_VALID_DIST_MM    10     // Minimum detectable distance (1 cm, near-field limit)
#define MAX_VALID_DIST_MM  3500     // Maximum detectable distance (3.5 meters)

SparkFun_VL53L5CX tof_sensor;
VL53L5CX_ResultsData measurementData;

// Range testing statistics (persisted across runtime)
int16_t g_min_observed_mm = 9999;
int16_t g_max_observed_mm = 0;
uint32_t g_frame_counter   = 0;
bool     g_sensor_ready    = false;
bool     g_binary_mode     = false; // Default: ASCII table mode for Serial Monitor. Send 'B' for GUI.

// 210-byte binary packet structure for PC Visualizer GUI
#pragma pack(push, 1)
struct LidarPacket {
  uint8_t  magic[2];       // 0xAA, 0x55
  uint32_t frame_count;    // Incremental frame counter
  uint16_t closest_mm;     // Closest target distance in mm
  float    centroid_col;   // Sub-zone column (0.0 to 7.0)
  float    centroid_row;   // Sub-zone row (0.0 to 7.0)
  uint8_t  cluster_size;   // Number of zones detecting the obstacle
  int16_t  distances[64];  // 64 individual zone distance measurements (in mm)
  uint8_t  statuses[64];   // 64 individual zone target status codes
  uint8_t  checksum;       // XOR checksum of payload
};
#pragma pack(pop)

LidarPacket packet;

inline bool isValidTarget(int16_t dist, uint8_t status) {
  if (dist < MIN_VALID_DIST_MM || dist > MAX_VALID_DIST_MM) return false;
  // Status: 5 = Range Valid, 6 = Wrap target, 9 = Valid high ambient, 0 = OK,
  // 4 = Pulse consistency, 10 = Valid low signal, 12 = Near-field consistency, 13 = Blur target
  return (status == 5 || status == 6 || status == 9 || status == 0 ||
          status == 4 || status == 10 || status == 12 || status == 13);
}

inline int getZoneIndex(int col, int row) {
  // Mirror horizontally so visualizer / matrix matches real-world left/right
  return (7 - col) + (row * 8);
}

// I2C Scanner to verify physical connection before firmware upload
bool scanI2C() {
  Serial.println("[I2C] Scanning bus on SDA=GPIO21, SCL=GPIO47...");
  byte error, address;
  int nDevices = 0;
  bool found_sensor = false;

  for (address = 1; address < 127; address++) {
    Wire.beginTransmission(address);
    error = Wire.endTransmission();

    if (error == 0) {
      Serial.printf("[I2C] Device found at 7-bit address 0x%02X", address);
      if (address == 0x29) {
        Serial.println("  <-- ST VL53L5CX Time-of-Flight Sensor DETECTED!");
        found_sensor = true;
      } else {
        Serial.println();
      }
      nDevices++;
    }
  }

  if (nDevices == 0) {
    Serial.println("[I2C ERROR] No I2C devices found!");
    Serial.println("            Check wiring: SDA -> GPIO 21, SCL -> GPIO 47, 3.3V & GND");
  } else {
    Serial.printf("[I2C] Scan complete. Found %d device(s).\n", nDevices);
  }
  return found_sensor;
}

void computeObstacleTelemetry() {
  packet.closest_mm = 9999;
  packet.cluster_size = 0;

  // Step 1: Copy distances and find closest valid reading
  for (int r = 0; r < 8; r++) {
    for (int c = 0; c < 8; c++) {
      int idx = getZoneIndex(c, r);
      int16_t dist = measurementData.distance_mm[idx];
      uint8_t stat = measurementData.target_status[idx];

      packet.distances[r * 8 + c] = dist;
      packet.statuses[r * 8 + c] = stat;

      if (isValidTarget(dist, stat)) {
        if (dist < packet.closest_mm) {
          packet.closest_mm = dist;
        }
        if (dist < g_min_observed_mm) {
          g_min_observed_mm = dist;
        }
        if (dist > g_max_observed_mm) {
          g_max_observed_mm = dist;
        }
      }
    }
  }

  // If no obstacle in range
  if (packet.closest_mm > MAX_VALID_DIST_MM) {
    packet.closest_mm = 0;
    packet.centroid_col = 3.5f;
    packet.centroid_row = 3.5f;
    packet.cluster_size = 0;
    return;
  }

  // Step 2: Compute weighted centroid of foreground obstacle (within +20% / 120mm)
  int depth_tolerance = (int)fmaxf(120.0f, (float)packet.closest_mm * 0.20f);
  int max_cluster_dist = packet.closest_mm + depth_tolerance;

  float sum_weights = 0.0f;
  float sum_col = 0.0f;
  float sum_row = 0.0f;

  for (int r = 0; r < 8; r++) {
    for (int c = 0; c < 8; c++) {
      int idx = getZoneIndex(c, r);
      int16_t dist = measurementData.distance_mm[idx];
      uint8_t stat = measurementData.target_status[idx];

      if (isValidTarget(dist, stat) && dist <= max_cluster_dist) {
        float weight = (float)(max_cluster_dist - dist + 1);
        sum_weights += weight;
        sum_col += (float)c * weight;
        sum_row += (float)r * weight;
        packet.cluster_size++;
      }
    }
  }

  if (sum_weights > 0.0f) {
    packet.centroid_col = sum_col / sum_weights;
    packet.centroid_row = sum_row / sum_weights;
  } else {
    packet.centroid_col = 3.5f;
    packet.centroid_row = 3.5f;
  }
}

// Print formatted 8x8 ASCII table for Arduino Serial Monitor / Terminal testing
void printAsciiReport() {
  const char* h_dir = (packet.centroid_col < 2.6f) ? "LEFT" : ((packet.centroid_col > 4.4f) ? "RIGHT" : "CENTER");
  const char* v_dir = (packet.centroid_row < 2.6f) ? "TOP"  : ((packet.centroid_row > 4.4f) ? "BOTTOM" : "MID");

  Serial.println("\n================================================================================");
  Serial.printf("  VL53L5CX 8x8 LiDAR RANGE & DIAGNOSTICS TEST  |  Frame: #%lu\n", (unsigned long)g_frame_counter);
  Serial.println("================================================================================");

  if (packet.closest_mm > 0) {
    const char* alert_level = "CLEAR";
    if (packet.closest_mm < 30)        alert_level = ">>> CRITICAL: TOO CLOSE (< 3 cm) <<<";
    else if (packet.closest_mm < 500)  alert_level = ">>> DANGER: < 50 cm <<<";
    else if (packet.closest_mm < 1000) alert_level = "** CAUTION: 50-100 cm **";
    else                               alert_level = "SAFE: > 100 cm";

    Serial.printf("  CLOSEST TARGET : %.1f cm (%d mm)  -->  %s\n",
                  packet.closest_mm / 10.0f, packet.closest_mm, alert_level);
    Serial.printf("  DIRECTION      : [%s-%s] (Col: %.1f, Row: %.1f) | Zones Active: %d/64\n",
                  v_dir, h_dir, packet.centroid_col, packet.centroid_row, packet.cluster_size);
  } else {
    Serial.println("  CLOSEST TARGET : None in range (Clear > 3.5 m)");
  }

  Serial.printf("  RANGE ENVELOPE : MIN Observed = %.1f cm (%d mm) | MAX Observed = %.1f cm (%d mm)\n",
                g_min_observed_mm < 9000 ? g_min_observed_mm / 10.0f : 0.0f,
                g_min_observed_mm < 9000 ? g_min_observed_mm : 0,
                g_max_observed_mm / 10.0f, g_max_observed_mm);

  Serial.println("--------------------------------------------------------------------------------");
  Serial.println("  8x8 DISTANCE MATRIX (values in centimeters, [<3] = near limit, [XX] = closest):");
  Serial.println("  +----+----+----+----+----+----+----+----+");

  int closest_r = (int)roundf(packet.centroid_row);
  int closest_c = (int)roundf(packet.centroid_col);

  for (int r = 0; r < 8; r++) {
    Serial.print("  |");
    for (int c = 0; c < 8; c++) {
      int idx = r * 8 + c;
      int16_t d = packet.distances[idx];
      uint8_t st = packet.statuses[idx];

      if (isValidTarget(d, st)) {
        if (d < 30) {
          Serial.print("[<3]");
        } else {
          int cm = d / 10;
          if (packet.closest_mm > 0 && r == closest_r && c == closest_c) {
            Serial.printf("[%2d]", cm);
          } else {
            Serial.printf(" %2d ", cm);
          }
        }
      } else {
        Serial.print(" -- ");
      }
      Serial.print("|");
    }
    Serial.println();
  }
  Serial.println("  +----+----+----+----+----+----+----+----+");

  // Distance Bar Gauge
  Serial.print("  DISTANCE GAUGE : [");
  int bar_units = (packet.closest_mm > 0) ? (packet.closest_mm * 30 / 3500) : 0;
  if (bar_units > 30) bar_units = 30;
  for (int i = 0; i < 30; i++) {
    if (i < bar_units) Serial.print("=");
    else Serial.print(" ");
  }
  Serial.printf("] %.1f cm\n", packet.closest_mm / 10.0f);
  Serial.println("================================================================================");
}

void setup() {
  pinMode(STATUS_LED_PIN, OUTPUT);
  digitalWrite(STATUS_LED_PIN, LOW);

  // Initialize USB Serial
  Serial.begin(SERIAL_BAUD);

  // Allow USB CDC host connection to stabilize
  uint32_t start_ms = millis();
  while (!Serial && (millis() - start_ms < 2500)) {
    delay(10);
  }
  delay(300);

  Serial.println("\n\n");
  Serial.println("****************************************************************");
  Serial.println("  SENSORY-PIN: VL53L5CX 8x8 LiDAR Range & Hardware Tester");
  Serial.println("  Board: ESP32-S3 WROOM | Baud: 921600");
  Serial.println("****************************************************************");

  // Initialize I2C Bus on GPIO 21 (SDA) and GPIO 47 (SCL)
  Wire.begin(I2C_SDA_PIN, I2C_SCL_PIN);
  Wire.setClock(400000); // 400 kHz Fast-Mode
  delay(200);

  // Run I2C Scanner to verify connection
  scanI2C();
  delay(100);

  Serial.println("\n[INIT] Uploading ST VL53L5CX firmware blob over I2C (~86 KB)...");
  Serial.println("       (This typically takes 2 to 4 seconds, please wait)");

  int retry_count = 0;
  while (!tof_sensor.begin() && retry_count < 4) {
    retry_count++;
    Serial.printf("[WARN] sensor.begin() attempt %d failed. Retrying in 500ms...\n", retry_count);
    delay(500);
  }

  if (retry_count >= 4) {
    Serial.println("\n[ERROR] VL53L5CX initialization FAILED!");
    Serial.println("        Please verify:");
    Serial.println("        1. 3.3V and GND wires are firmly seated.");
    Serial.println("        2. SDA wire connects to GPIO 21.");
    Serial.println("        3. SCL wire connects to GPIO 47.");
    Serial.println("        4. Sensor LPn pin (if broken out) is tied to 3.3V.");

    while (true) {
      digitalWrite(STATUS_LED_PIN, HIGH); delay(150);
      digitalWrite(STATUS_LED_PIN, LOW);  delay(150);
    }
  }

  Serial.println("[SUCCESS] VL53L5CX firmware uploaded & initialized successfully!");

  // Configure 8x8 resolution (64 zones)
  tof_sensor.setResolution(8 * 8);

  // 15 Hz measurement frequency (optimal balance of range and response speed)
  tof_sensor.setRangingFrequency(15);

  // Start continuous ranging
  tof_sensor.startRanging();

  g_sensor_ready = true;
  packet.magic[0] = 0xAA;
  packet.magic[1] = 0x55;

  Serial.println("[READY] 8x8 Time-of-Flight ranging active @ 15 Hz.");
  Serial.println("        Move your hand or an object in front of the sensor to test range!");
  Serial.println("----------------------------------------------------------------\n");

  digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
  // Listen for control commands from Serial Monitor or Python Visualizer
  while (Serial.available()) {
    char cmd = (char)Serial.read();
    if (cmd == 'B' || cmd == 'b') {
      g_binary_mode = true; // Switch to binary packet mode for Python GUI
    } else if (cmd == 'T' || cmd == 't') {
      g_binary_mode = false; // Switch to ASCII human-readable text mode
    } else if (cmd == 'R' || cmd == 'r') {
      g_min_observed_mm = 9999;
      g_max_observed_mm = 0;
      if (!g_binary_mode) {
        Serial.println("[RESET] Range envelope statistics reset.");
      }
    }
  }

  if (!g_sensor_ready) {
    delay(100);
    return;
  }

  if (tof_sensor.isDataReady()) {
    if (tof_sensor.getRangingData(&measurementData)) {
      g_frame_counter++;
      packet.frame_count = g_frame_counter;

      computeObstacleTelemetry();

      // Compute XOR checksum
      uint8_t csum = 0;
      uint8_t *raw = (uint8_t*)&packet;
      for (size_t i = 0; i < sizeof(LidarPacket) - 1; i++) {
        csum ^= raw[i];
      }
      packet.checksum = csum;

      if (g_binary_mode) {
        // Stream binary packet for Python GUI visualizer
        Serial.write((uint8_t*)&packet, sizeof(LidarPacket));
      } else {
        // Print formatted ASCII table report every 15 frames (~1 second)
        if (g_frame_counter % 15 == 0) {
          printAsciiReport();
        }
      }

      // Visual LED feedback
      if (packet.closest_mm > 0 && packet.closest_mm < 500) {
        digitalWrite(STATUS_LED_PIN, HIGH); // Solid ON when obstacle is closer than 50cm
      } else {
        static bool led_state = false;
        led_state = !led_state;
        digitalWrite(STATUS_LED_PIN, led_state); // Heartbeat flash
      }
    }
  }

  delay(5);
}
