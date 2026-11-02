import serial
import serial.tools.list_ports
import time
import sys

def find_esp32_port():
    ports = list(serial.tools.list_ports.comports())
    for p in ports:
        # Check for Espressif or USB Serial Device
        desc = p.description.lower()
        if "usb" in desc or "serial" in desc or "ch340" in desc or "cp210" in desc:
            return p.device
    if ports:
        return ports[0].device
    return "COM9"

port = find_esp32_port()
baud = 115200

print(f"Connecting to ESP32 on {port} @ {baud} baud...")
print("Press Ctrl+C at any time to exit.\n")

try:
    ser = serial.Serial(port, baud, timeout=1)
    ser.dtr = True
    ser.rts = True
    time.sleep(0.5)

    print("================ LIVE TRACKING STREAM ================\n")
    while True:
        line = ser.readline().decode('utf-8', errors='ignore').strip()
        if line:
            print(line)
            sys.stdout.flush()

except KeyboardInterrupt:
    print("\n[Exited monitor]")
except Exception as e:
    print(f"\n[Error]: {e}")
finally:
    try:
        ser.close()
    except Exception:
        pass

