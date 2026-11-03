"""
=============================================================================
SENSORY-PIN: STANDALONE LiDAR CLI RANGE & ACCURACY TESTER
=============================================================================
Terminal-based diagnostic tool to test the VL53L5CX 8x8 sensor range and accuracy
without requiring an OpenCV graphical window.

Outputs:
  - Real-time 8x8 grid of distance measurements (in centimeters)
  - Closest target distance, angle, and cluster size
  - Min/Max range envelope tracking
  - Visual distance bar meter
=============================================================================
"""

import time
import os
import sys
import serial
import serial.tools.list_ports

BAUD = 921600

def find_esp32_port():
    ports = list(serial.tools.list_ports.comports())
    for p in ports:
        desc = p.description.lower()
        if "usb" in desc or "serial" in desc or "ch340" in desc or "cp210" in desc or "jtag" in desc:
            return p.device
    if ports:
        return ports[0].device
    return "COM9"

PORT = find_esp32_port()

print(f"Connecting to ESP32 on {PORT} @ {BAUD} baud...")
try:
    ser = serial.Serial(PORT, BAUD, timeout=1)
    ser.dtr = True
    ser.rts = False
    time.sleep(0.5)
    # Tell firmware to stay in or switch to ASCII text mode
    ser.write(b"T\n")
    time.sleep(0.2)
    ser.reset_input_buffer()
except Exception as e:
    print(f"Error opening {PORT}: {e}")
    print("Ensure the ESP32 is plugged in and no other monitor (or visualizer) is using this port.")
    sys.exit(1)

print(f"Connected to {PORT}! Reading live 8x8 LiDAR diagnostics...\n")
print("Press Ctrl+C to stop.\n")
time.sleep(1)

try:
    while True:
        line = ser.readline().decode('latin1', errors='ignore')
        if line:
            sys.stdout.write(line)
            sys.stdout.flush()
except KeyboardInterrupt:
    print("\n[INFO] Stopped LiDAR CLI monitor.")
finally:
    try:
        ser.close()
    except Exception:
        pass

