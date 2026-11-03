"""
=============================================================================
SENSORY-PIN: VL53L5CX 8x8 LiDAR DEPTH VISUALIZER & RANGE TESTER
=============================================================================
Interactive standalone visualizer for testing and calibrating the 8x8 Time-of-Flight
sensor without running camera computer vision.

Features:
  - 8x8 Matrix Heatmap: Displays individual distance (in cm) inside all 64 zones.
  - Sub-Pixel Centroid Tracking: Crosshair reticle tracks the obstacle in real-time.
  - Range Testing Metrics: Tracks Min Range, Max Range, and Active Zones.
  - Visual Distance Gauge: 0 to 350 cm analog bar meter.
  - Controls: Press 'r' to reset range test counters, 'q' to quit.
=============================================================================
"""

import time
import struct
import cv2
import numpy as np
import serial
import serial.tools.list_ports

BAUD = 921600
WINDOW_NAME = "Sensory-Pin: VL53L5CX 8x8 LiDAR Depth Visualizer"
PACKET_SIZE = 210  # 2 + 4 + 2 + 4 + 4 + 1 + 128 + 64 + 1

def auto_detect_port():
    ports = list(serial.tools.list_ports.comports())
    for p in ports:
        desc = p.description.lower()
        if "usb" in desc or "serial" in desc or "ch340" in desc or "cp210" in desc or "jtag" in desc:
            return p.device
    if ports:
        return ports[0].device
    return "COM9"

PORT = auto_detect_port()

print(f"Connecting to ESP32 on {PORT} @ {BAUD} baud...")
ser = serial.Serial()
ser.port = PORT
ser.baudrate = BAUD
ser.timeout = 0.5
ser.dtr = True
ser.rts = False

try:
    ser.open()
except Exception as e:
    print(f"Could not open {PORT}: {e}")
    print("Please make sure the board is plugged in and no Serial Monitor is running.")
    exit(1)

try:
    ser.set_buffer_size(rx_size=1 << 20, tx_size=4096)
except AttributeError:
    pass

ser.reset_input_buffer()
# Command ESP32 firmware to switch to binary packet stream
ser.write(b"B\n")
time.sleep(0.1)
ser.reset_input_buffer()

print(f"Connected to {PORT}! Streaming 8x8 LiDAR packets.")
print("Controls: 'r' to reset min/max range test, 'q' to quit.\n")

cv2.namedWindow(WINDOW_NAME, cv2.WINDOW_AUTOSIZE)

def read_exact(ser_obj, n):
    data = bytearray()
    while len(data) < n:
        chunk = ser_obj.read(n - len(data))
        if not chunk:
            break
        data.extend(chunk)
    return bytes(data)

VALID_STATUSES = (5, 6, 9, 0, 4, 10, 12, 13)

def get_color_for_dist(dist_mm, stat):
    # Invalid or clear
    if stat not in VALID_STATUSES or dist_mm < 10 or dist_mm > 3500:
        return (40, 40, 40), (120, 120, 120)  # Dark Gray bg, light gray text

    # Critical Near-Field (<3cm / 30mm) - Magenta Alert
    if dist_mm < 30:
        return (220, 20, 220), (255, 255, 255)

    # Red (<50cm), Yellow (50-100cm), Green (100-200cm), Blue (>200cm)
    if dist_mm < 500:
        ratio = max(0.0, (dist_mm - 30) / 470.0)
        bg = (0, int(ratio * 80), int(255 - ratio * 50))
        fg = (255, 255, 255)
    elif dist_mm < 1000:
        ratio = (dist_mm - 500) / 500.0
        bg = (0, int(180 + ratio * 75), 255)  # Orange to Yellow
        fg = (0, 0, 0)
    elif dist_mm < 2000:
        ratio = (dist_mm - 1000) / 1000.0
        bg = (int(ratio * 50), int(220 - ratio * 40), int(80 + ratio * 100))
        fg = (0, 0, 0)
    else:
        bg = (200, 140, 0)  # Cyan/Blue
        fg = (255, 255, 255)

    return bg, fg

# Range test statistics
min_observed_mm = 9999
max_observed_mm = 0
frame_count = 0
fps = 0.0
t_fps = time.time()
sync_buf = bytearray()

try:
    while True:
        # Prevent queue latency
        if ser.in_waiting > 1000:
            ser.reset_input_buffer()
            sync_buf.clear()

        # Find 0xAA, 0x55 magic bytes
        while len(sync_buf) < 2:
            b = ser.read(1)
            if not b:
                break
            sync_buf.extend(b)
            if len(sync_buf) == 2 and (sync_buf[0] != 0xAA or sync_buf[1] != 0x55):
                sync_buf.pop(0)

        if len(sync_buf) < 2:
            continue

        # Read remaining 208 bytes of payload
        payload = read_exact(ser, PACKET_SIZE - 2)
        sync_buf.clear()
        if len(payload) < (PACKET_SIZE - 2):
            continue

        # Unpack payload
        # frame_count (I), closest_mm (H), centroid_col (f), centroid_row (f), cluster_size (B)
        hdr_data = struct.unpack("<IHffB", payload[0:15])
        esp_frame = hdr_data[0]
        closest_mm = hdr_data[1]
        centroid_col = hdr_data[2]
        centroid_row = hdr_data[3]
        cluster_size = hdr_data[4]

        # 64 distances (64h = 128 bytes)
        distances = struct.unpack("<64h", payload[15:143])
        # 64 statuses (64B = 64 bytes)
        statuses = struct.unpack("<64B", payload[143:207])
        checksum = payload[207]

        # Update FPS
        frame_count += 1
        if time.time() - t_fps >= 0.5:
            fps = frame_count / (time.time() - t_fps)
            frame_count = 0
            t_fps = time.time()

        # Update Range Test stats
        if closest_mm > 0:
            if closest_mm < min_observed_mm:
                min_observed_mm = closest_mm
            if closest_mm > max_observed_mm:
                max_observed_mm = closest_mm

        # ---- RENDER GUI CANVAS (780 x 620 pixels) ----
        canvas = np.zeros((620, 780, 3), dtype=np.uint8)
        canvas[:] = (25, 25, 25)  # Dark slate background

        # Header Title
        cv2.rectangle(canvas, (0, 0), (780, 50), (15, 15, 15), -1)
        cv2.putText(canvas, "Sensory-Pin: VL53L5CX 8x8 LiDAR Spatial Depth & Range Tester",
                    (15, 32), cv2.FONT_HERSHEY_SIMPLEX, 0.65, (255, 255, 255), 2)
        cv2.putText(canvas, f"FPS: {fps:.1f}", (680, 32), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 255, 0), 1)

        # ---- LEFT: 8x8 HEATMAP GRID (440 x 440 pixels) ----
        grid_x0, grid_y0 = 20, 70
        cell_size = 54
        valid_zones = 0

        for r in range(8):
            for c in range(8):
                idx = r * 8 + c
                d = distances[idx]
                st = statuses[idx]

                cx = grid_x0 + c * cell_size
                cy = grid_y0 + r * cell_size

                bg_col, fg_col = get_color_for_dist(d, st)
                cv2.rectangle(canvas, (cx, cy), (cx + cell_size - 2, cy + cell_size - 2), bg_col, -1)

                if st in VALID_STATUSES and 10 <= d <= 3500:
                    valid_zones += 1
                    txt = "<3" if d < 30 else f"{d//10}"  # Show '<3' for <3cm near-field, or distance in cm
                    t_scale = 0.55 if len(txt) <= 2 else 0.45
                    (tw, th), _ = cv2.getTextSize(txt, cv2.FONT_HERSHEY_SIMPLEX, t_scale, 1)
                    tx = cx + (cell_size - tw) // 2
                    ty = cy + (cell_size + th) // 2
                    cv2.putText(canvas, txt, (tx, ty), cv2.FONT_HERSHEY_SIMPLEX, t_scale, fg_col, 1)
                else:
                    cv2.putText(canvas, "-", (cx + 22, cy + 32), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (70, 70, 70), 1)

        # Draw Grid Outline
        cv2.rectangle(canvas, (grid_x0 - 2, grid_y0 - 2),
                      (grid_x0 + 8 * cell_size, grid_y0 + 8 * cell_size), (80, 80, 80), 2)

        # Draw Centroid Target Reticle if obstacle is active
        if closest_mm > 0 and 0.0 <= centroid_col <= 7.0 and 0.0 <= centroid_row <= 7.0:
            rx = int(grid_x0 + centroid_col * cell_size + cell_size / 2)
            ry = int(grid_y0 + centroid_row * cell_size + cell_size / 2)
            cv2.circle(canvas, (rx, ry), 18, (0, 0, 255), 2)
            cv2.circle(canvas, (rx, ry), 4, (0, 255, 255), -1)
            cv2.line(canvas, (rx - 24, ry), (rx + 24, ry), (0, 0, 255), 2)
            cv2.line(canvas, (rx, ry - 24), (rx, ry + 24), (0, 0, 255), 2)

        # Direction Sectors
        dir_h = "LEFT" if centroid_col < 2.6 else ("RIGHT" if centroid_col > 4.4 else "CENTER")
        dir_v = "TOP" if centroid_row < 2.6 else ("BOTTOM" if centroid_row > 4.4 else "MID")
        dir_full = f"{dir_v}-{dir_h}" if closest_mm > 0 else "NONE"

        # ---- RIGHT: TELEMETRY & RANGE TEST PANEL ----
        panel_x = 480
        cv2.rectangle(canvas, (panel_x, 70), (760, 505), (15, 15, 15), -1)
        cv2.rectangle(canvas, (panel_x, 70), (760, 505), (50, 50, 50), 1)

        # Alert Status Badge
        if 0 < closest_mm < 30:
            badge_text = "CRITICAL: TOO CLOSE (<3cm)"
            badge_color = (220, 20, 220) # Bright Magenta
        elif 30 <= closest_mm < 500:
            badge_text = "DANGER (<50cm)"
            badge_color = (0, 0, 255)
        elif closest_mm >= 500 and closest_mm < 1000:
            badge_text = "CAUTION (50-100cm)"
            badge_color = (0, 215, 255)
        elif closest_mm >= 1000 and closest_mm <= 3500:
            badge_text = "SAFE (1.0 - 3.5m)"
            badge_color = (0, 255, 0)
        else:
            badge_text = "CLEAR (> 3.5m)"
            badge_color = (255, 200, 0)

        cv2.rectangle(canvas, (panel_x + 10, 85), (panel_x + 270, 125), badge_color, -1)
        (bw, bh), _ = cv2.getTextSize(badge_text, cv2.FONT_HERSHEY_SIMPLEX, 0.55, 2)
        cv2.putText(canvas, badge_text, (panel_x + 10 + (260 - bw) // 2, 112),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 255) if badge_color == (0, 0, 255) or badge_color == (220, 20, 220) else (0, 0, 0), 2)

        # Closest Obstacle Distance
        cv2.putText(canvas, "CLOSEST DISTANCE:", (panel_x + 15, 155),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, (160, 160, 160), 1)
        if closest_mm > 0:
            if closest_mm < 30:
                d_str = "< 3.0 cm"
                cv2.putText(canvas, d_str, (panel_x + 15, 195),
                            cv2.FONT_HERSHEY_SIMPLEX, 1.1, badge_color, 2)
                cv2.putText(canvas, f"({closest_mm} mm - Near Limit)", (panel_x + 15, 215),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.45, (0, 200, 255), 1)
            else:
                d_str = f"{closest_mm / 10.0:.1f} cm"
                cv2.putText(canvas, d_str, (panel_x + 15, 195),
                            cv2.FONT_HERSHEY_SIMPLEX, 1.1, badge_color, 2)
                cv2.putText(canvas, f"({closest_mm} mm)", (panel_x + 155, 195),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.55, (180, 180, 180), 1)
        else:
            cv2.putText(canvas, "Out of Range", (panel_x + 15, 195),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.9, (120, 120, 120), 2)

        # Sector & Position
        cv2.line(canvas, (panel_x + 15, 215), (panel_x + 265, 215), (40, 40, 40), 1)
        cv2.putText(canvas, "OBSTACLE SECTOR:", (panel_x + 15, 235),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, (160, 160, 160), 1)
        cv2.putText(canvas, f"[{dir_full}]", (panel_x + 15, 262),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.75, (255, 255, 255), 2)

        # Active Zone Count
        cv2.putText(canvas, f"Active Zones: {valid_zones} / 64", (panel_x + 15, 292),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, (200, 200, 200), 1)

        # Range Test Minimum / Maximum Observed
        cv2.line(canvas, (panel_x + 15, 310), (panel_x + 265, 310), (40, 40, 40), 1)
        cv2.putText(canvas, "RANGE TESTING DIAGNOSTICS:", (panel_x + 15, 330),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, (0, 255, 255), 1)

        min_txt = f"{min_observed_mm/10:.1f} cm" if min_observed_mm < 9000 else "--"
        max_txt = f"{max_observed_mm/10:.1f} cm" if max_observed_mm > 0 else "--"
        cv2.putText(canvas, f"Min Range Observed: {min_txt}", (panel_x + 15, 360),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.48, (220, 220, 220), 1)
        cv2.putText(canvas, f"Max Range Observed: {max_txt}", (panel_x + 15, 385),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.48, (220, 220, 220), 1)

        # Analog Range Bar Gauge (0 to 350cm)
        cv2.putText(canvas, "RANGE GAUGE (0 to 3.5m):", (panel_x + 15, 420),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.42, (160, 160, 160), 1)
        gauge_w = 250
        cv2.rectangle(canvas, (panel_x + 15, 435), (panel_x + 15 + gauge_w, 455), (40, 40, 40), -1)

        if closest_mm > 0:
            fill_w = int(min(1.0, closest_mm / 3500.0) * gauge_w)
            cv2.rectangle(canvas, (panel_x + 15, 435), (panel_x + 15 + fill_w, 455), badge_color, -1)

        cv2.rectangle(canvas, (panel_x + 15, 435), (panel_x + 15 + gauge_w, 455), (100, 100, 100), 1)
        cv2.putText(canvas, "0m", (panel_x + 15, 472), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (120, 120, 120), 1)
        cv2.putText(canvas, "1.0m", (panel_x + 15 + int(gauge_w * 0.285), 472), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (120, 120, 120), 1)
        cv2.putText(canvas, "2.0m", (panel_x + 15 + int(gauge_w * 0.571), 472), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (120, 120, 120), 1)
        cv2.putText(canvas, "3.5m", (panel_x + 15 + gauge_w - 25, 472), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (120, 120, 120), 1)

        # Reset button hint
        cv2.putText(canvas, "[R] Reset Min/Max Stats  |  [Q] Quit", (panel_x + 15, 495),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.38, (140, 140, 140), 1)

        # ---- BOTTOM: COLOR LEGEND & STATUS BAR ----
        legend_y = 535
        cv2.rectangle(canvas, (0, 520), (780, 620), (12, 12, 12), -1)
        cv2.line(canvas, (0, 520), (780, 520), (45, 45, 45), 1)

        cv2.putText(canvas, "DISTANCE COLOR LEGEND (in Centimeters):", (20, 545),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.42, (180, 180, 180), 1)

        legends = [
            ("< 50cm (Close/Danger)", (0, 0, 255)),
            ("50-100cm (Caution)", (0, 215, 255)),
            ("100-200cm (Safe)", (0, 255, 0)),
            ("200-350cm (Far)", (200, 140, 0)),
            ("No Target (-)", (70, 70, 70))
        ]

        leg_x = 20
        for label, color in legends:
            cv2.rectangle(canvas, (leg_x, 560), (leg_x + 18, 575), color, -1)
            cv2.putText(canvas, label, (leg_x + 24, 573), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (200, 200, 200), 1)
            leg_x += 150

        cv2.putText(canvas, "Active Firmware: lidar_test.ino | 8x8 Multizone 15Hz | Native USB @ 921600 Baud",
                    (20, 605), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (100, 100, 100), 1)

        cv2.imshow(WINDOW_NAME, canvas)

        key = cv2.waitKey(1) & 0xFF
        if key == ord("q"):
            break
        elif key == ord("r"):
            min_observed_mm = 9999
            max_observed_mm = 0
            try:
                ser.write(b"R\n")
            except Exception:
                pass
            print("Range test stats reset.")

except KeyboardInterrupt:
    pass
finally:
    try:
        ser.write(b"T\n")  # Return firmware to text mode for Serial Monitor
        time.sleep(0.1)
        ser.close()
    except Exception:
        pass
    cv2.destroyAllWindows()
    print("Visualizer closed.")
