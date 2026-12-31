param(
    [Parameter(Mandatory = $false)]
    [string]$Port
)

$ErrorActionPreference = "Stop"
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mergedBin = Join-Path $dir "sensory-pin-v2.1.0-RELEASE-merged.bin"

if (-not $Port) {
    $ports = [System.IO.Ports.SerialPort]::GetPortNames()
    if ($ports.Count -eq 0) {
        Write-Error "No COM ports detected. Connect the ESP32-S3 (or enter BOOT+RST bootloader mode) and re-run with -Port COMx."
    }
    $Port = $ports[0]
    Write-Host "Auto-detected port: $Port"
}

$esptool = Get-ChildItem -Path `
    "$env:USERPROFILE\.platformio\packages\tool-esptool*", `
    "$env:LOCALAPPDATA\Arduino15\packages\esp32\tools\esptool_py" `
    -Filter "esptool*.exe" -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName

if (-not $esptool) {
    $cmd = Get-Command esptool, esptool.exe, esptool.py -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $esptool = $cmd.Source }
}

if (-not $esptool) {
    Write-Error "esptool not found. Install PlatformIO, Arduino ESP32 core, or 'pip install esptool'."
}

Write-Host "Flashing Sensory-Pin v2.1.0-RELEASE to $Port..."
& $esptool --chip esp32s3 --port $Port --baud 921600 write-flash -z 0x0000 $mergedBin
