# Sensory-Pin Production Firmware Binaries (`v2.1.0-RELEASE`)

Pre-built flashable binaries for **Freenove ESP32-S3 WROOM N16R8** (`dual_camera_lidar.ino`), built from `Hardware/Firmware/platformio.ini` (`[env:freenove_n16r8]`).

## Files
- `sensory-pin-v2.1.0-RELEASE-merged.bin` — All-in-one merged image (flash at `0x0000`)
- `bootloader.bin` (`0x0000`)
- `partitions.bin` (`0x8000`)
- `boot_app0.bin` (`0xe000`)
- `firmware.bin` (`0x10000`)
- `flash.ps1` — One-command PowerShell flasher

## Quick Flash (Windows PowerShell)
```powershell
.\Hardware\Firmware\binaries\v2.1.0-RELEASE\flash.ps1
# or specify a port:
.\Hardware\Firmware\binaries\v2.1.0-RELEASE\flash.ps1 -Port COM8
```

## Manual `esptool` Command
```powershell
esptool --chip esp32s3 --port COM8 --baud 921600 write-flash -z 0x0000 Hardware\Firmware\binaries\v2.1.0-RELEASE\sensory-pin-v2.1.0-RELEASE-merged.bin
```
*(If connecting over native USB and auto-reset fails, hold **BOOT**, press & release **RST**, then release **BOOT** before running.)*
