
#include <Wire.h>
#include <SparkFun_VL53L5CX_Library.h>
#include <math.h>

// ==========================================
// Hardware Pin Configuration (ESP32-S3)
// ==========================================
#define I2C_SDA_PIN      21    // User-configured SDA
#define I2C_SCL_PIN      47    // User-configured SCL
#define STATUS_LED_PIN    2    // On-board LED for visual feedback

// ==========================================
// Detection Settings
// ==========================================
#define MIN_VALID_DIST_MM    40     // Minimum detectable distance (4 cm)
#define MAX_VALID_DIST_MM   2500    // Maximum detectable distance (2.5 meters)
#define FOV_DEGREES         45.0f   // Total horizontal & vertical Field of View
#define INVERT_X            true    // Set true if mirror view is preferred (left-to-right matching real world)

SparkFun_VL53L5CX sensor;
VL53L5CX_ResultsData measurementData;

// Struct to store calculated 3D object position
struct ObjectPosition {
    bool detected;
    float x_mm;            // Horizontal offset (+: Right, -: Left)
    float y_mm;            // Vertical offset (+: Up, -: Down)
    float z_mm;            // Distance from sensor
    float centroid_col;    // Sub-zone column (0.0 to 7.0)
    float centroid_row;    // Sub-zone row (0.0 to 7.0)
    int cluster_size;      // Number of zones covering the object
    int min_dist_mm;       // Closest single reading
    const char* horizontal_sector; // "Left", "Center", "Right"
    const char* vertical_sector;   // "Top", "Middle", "Bottom"
};

// Check if a zone reading is valid
inline bool isValidTarget(int16_t dist, uint8_t status) {
    if (dist < MIN_VALID_DIST_MM || dist > MAX_VALID_DIST_MM) return false;
    // 5 = Range Valid, 6 = Wrap target, 9 = Valid with high ambient light
    return (status == 5 || status == 6 || status == 9 || status == 0);
}

// Map 2D grid coordinates (col, row) to VL53L5CX 64-zone array index
inline int getZoneIndex(int col, int row) {
    if (INVERT_X) {
        return (7 - col) + (row * 8);
    }
    return col + (row * 8);
}

// Object detection and 3D positioning algorithm
ObjectPosition findObjectPosition(const VL53L5CX_ResultsData &data) {
    ObjectPosition obj;
    obj.detected = false;
    obj.cluster_size = 0;
    obj.min_dist_mm = 99999;

    // Step 1: Find closest distance in the valid range
    for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 8; c++) {
            int idx = getZoneIndex(c, r);
            int16_t dist = data.distance_mm[idx];
            uint8_t stat = data.target_status[idx];

            if (isValidTarget(dist, stat)) {
                if (dist < obj.min_dist_mm) {
                    obj.min_dist_mm = dist;
                }
            }
        }
    }

    // No valid object detected
    if (obj.min_dist_mm > MAX_VALID_DIST_MM) {
        return obj;
    }

    // Step 2: Cluster points belonging to foreground object
    // Object depth threshold: up to 150mm or +20% beyond the closest point
    int depth_tolerance = (int)fmaxf(120.0f, (float)obj.min_dist_mm * 0.20f);
    int max_cluster_dist = obj.min_dist_mm + depth_tolerance;

    float sum_weights = 0.0f;
    float sum_col = 0.0f;
    float sum_row = 0.0f;
    float sum_z = 0.0f;

    for (int r = 0; r < 8; r++) {
        for (int c = 0; c < 8; c++) {
            int idx = getZoneIndex(c, r);
            int16_t dist = data.distance_mm[idx];
            uint8_t stat = data.target_status[idx];

            if (isValidTarget(dist, stat) && dist <= max_cluster_dist) {
                // Weight closer points higher
                float weight = (float)(max_cluster_dist - dist + 1);
                sum_weights += weight;
                sum_col += (float)c * weight;
                sum_row += (float)r * weight;
                sum_z += (float)dist * weight;
                obj.cluster_size++;
            }
        }
    }

    if (sum_weights <= 0.0f || obj.cluster_size == 0) {
        return obj;
    }

    // Step 3: Compute weighted sub-pixel centroid
    obj.detected = true;
    obj.centroid_col = sum_col / sum_weights;  // 0.0 (left) to 7.0 (right)
    obj.centroid_row = sum_row / sum_weights;  // 0.0 (top) to 7.0 (bottom)
    obj.z_mm = sum_z / sum_weights;

    // Step 4: Real-world 3D Math (Field of view is ~45 deg, centered at 3.5)
    // Normalized offset: -1.0 (Left/Bottom) to +1.0 (Right/Top)
    float norm_x = (obj.centroid_col - 3.5f) / 3.5f;
    float norm_y = (3.5f - obj.centroid_row) / 3.5f;

    float half_fov_rad = (FOV_DEGREES * 0.5f) * (M_PI / 180.0f);
    float angle_x = norm_x * half_fov_rad;
    float angle_y = norm_y * half_fov_rad;

    obj.x_mm = obj.z_mm * tanf(angle_x);
    obj.y_mm = obj.z_mm * tanf(angle_y);

    // Step 5: Direction Sector Labeling
    if (obj.centroid_col < 2.6f) {
        obj.horizontal_sector = "Left";
    } else if (obj.centroid_col > 4.4f) {
        obj.horizontal_sector = "Right";
    } else {
        obj.horizontal_sector = "Center";
    }

    if (obj.centroid_row < 2.6f) {
        obj.vertical_sector = "Top";
    } else if (obj.centroid_row > 4.4f) {
        obj.vertical_sector = "Bottom";
    } else {
        obj.vertical_sector = "Mid";
    }

    return obj;
}

// Print compact 8x8 radar view into Serial Monitor
void printRadarView(const VL53L5CX_ResultsData &data, const ObjectPosition &obj) {
    Serial.println("\n+-----------------------+");
    Serial.println("| 8x8 FOV Object Radar  |");
    Serial.println("+-----------------------+");
    
    int center_col = obj.detected ? (int)roundf(obj.centroid_col) : -1;
    int center_row = obj.detected ? (int)roundf(obj.centroid_row) : -1;

    for (int r = 0; r < 8; r++) {
        Serial.print("| ");
        for (int c = 0; c < 8; c++) {
            int idx = getZoneIndex(c, r);
            int16_t dist = data.distance_mm[idx];
            uint8_t stat = data.target_status[idx];

            if (r == center_row && c == center_col) {
                Serial.print(" # "); // Object Centroid
            } else if (isValidTarget(dist, stat) && obj.detected && dist <= (obj.min_dist_mm + 150)) {
                Serial.print(" * "); // Object Body
            } else {
                Serial.print(" . "); // Empty / Background
            }
        }
        Serial.println(" |");
    }
    Serial.println("+-----------------------+");
    Serial.println("  Legend: [#] Center  [*] Object  [.] Clear\n");
}

void setup() {
    pinMode(STATUS_LED_PIN, OUTPUT);
    digitalWrite(STATUS_LED_PIN, LOW);

    // Initialize USB Serial
    Serial.begin(115200);
    // Wait for USB Serial connection (up to 3 seconds)
    uint32_t wait_start = millis();
    while (!Serial && (millis() - wait_start < 3000)) {
        delay(10);
    }
    delay(500);

    Serial.println("============================================");
    Serial.println("  ESP32-S3 + VL53L5CX 3D Object Tracking   ");
    Serial.println("============================================");
    Serial.printf("Configuring I2C: SDA=GPIO%d, SCL=GPIO%d\n", I2C_SDA_PIN, I2C_SCL_PIN);

    // Initialize I2C with user's specific pins (21 & 47)
    Wire.begin(I2C_SDA_PIN, I2C_SCL_PIN);
    Wire.setClock(400000); // 400kHz Fast Mode

    Serial.println("Initializing VL53L5CX sensor (loading firmware)...");

    if (!sensor.begin()) {
        Serial.println("[ERROR] VL53L5CX sensor not detected!");
        Serial.println("Please check:");
        Serial.println("  1. SDA connected to GPIO 21");
        Serial.println("  2. SCL connected to GPIO 47");
        Serial.println("  3. 3.3V and GND power supply connected");

        while (true) {
            // Blink LED rapidly to indicate sensor error
            digitalWrite(STATUS_LED_PIN, HIGH);
            delay(150);
            digitalWrite(STATUS_LED_PIN, LOW);
            delay(150);
        }
    }

    Serial.println("[SUCCESS] VL53L5CX Initialized!");

    // Configure 8x8 resolution (64 zones)
    sensor.setResolution(8 * 8);

    // 15 Hz measurement frequency (optimal for 8x8 continuous tracking)
    sensor.setRangingFrequency(15);

    // Start measurements
    sensor.startRanging();

    Serial.println("[READY] Object tracking running @ 15Hz.\n");
    digitalWrite(STATUS_LED_PIN, HIGH);
}

void loop() {
    static uint32_t frame_count = 0;

    if (sensor.isDataReady()) {
        if (sensor.getRangingData(&measurementData)) {
            frame_count++;

            // Calculate object position
            ObjectPosition obj = findObjectPosition(measurementData);

            if (obj.detected) {
                digitalWrite(STATUS_LED_PIN, HIGH);

                // Print tracking data
                Serial.printf("[TRACK] Dir: [%s-%s] | Distance (Z): %.0f mm (%.1f cm)\n",
                              obj.vertical_sector, obj.horizontal_sector, obj.z_mm, obj.z_mm / 10.0f);
                Serial.printf("        Offset: X=%.0f mm (%s), Y=%.0f mm (%s) | Zones: %d\n",
                              fabsf(obj.x_mm), (obj.x_mm >= 0 ? "Right" : "Left"),
                              fabsf(obj.y_mm), (obj.y_mm >= 0 ? "Up" : "Down"),
                              obj.cluster_size);
            } else {
                digitalWrite(STATUS_LED_PIN, LOW);
                Serial.println("[CLEAR] No object within range.");
            }

            // Print radar visualizer every 15 frames (~1 second)
            if (frame_count % 15 == 0) {
                printRadarView(measurementData, obj);
            }
        }
    }

    delay(5);
}
