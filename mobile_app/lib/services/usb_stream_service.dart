import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:usb_serial/usb_serial.dart';
import '../models/stream_frame.dart';
import '../models/app_config.dart';

/// Service responsible for finding, connecting to, and streaming data from the
/// ESP32-S3 microcontroller via USB-C OTG cable using the 6-byte dual-core protocol.
class UsbStreamService {
  UsbPort? _port;
  StreamSubscription<Uint8List>? _subscription;
  
  final StreamController<StreamFrame> _frameController = StreamController<StreamFrame>.broadcast();
  Stream<StreamFrame> get frameStream => _frameController.stream;

  final StreamController<ConnectionStatus> _statusController = StreamController<ConnectionStatus>.broadcast();
  Stream<ConnectionStatus> get statusStream => _statusController.stream;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  ConnectionStatus get status => _status;

  final List<int> _rxBuffer = [];
  static const int minFrameSize = 1000;
  static const int maxFrameSize = 150000;

  int? _headerMode; // 6 for dual-core (with LiDAR), 4 for camera-only

  /// Scan for connected USB devices
  Future<List<UsbDevice>> getAvailableDevices() async {
    try {
      final devices = await UsbSerial.listDevices();
      return devices;
    } catch (e) {
      debugPrint('[USB] Error listing devices: $e');
      return [];
    }
  }

  /// Connect to ESP32-S3 via USB Serial
  Future<bool> connect({
    UsbDevice? device,
    int baudRate = 921600,
  }) async {
    _updateStatus(ConnectionStatus.connecting);
    _rxBuffer.clear();
    _headerMode = null;

    try {
      UsbDevice? targetDevice = device;
      if (targetDevice == null) {
        final devices = await getAvailableDevices();
        if (devices.isEmpty) {
          debugPrint('[USB] No USB devices found');
          _updateStatus(ConnectionStatus.error);
          return false;
        }
        targetDevice = devices.first;
      }

      debugPrint('[USB] Connecting to ${targetDevice.deviceName} (VID: ${targetDevice.vid}, PID: ${targetDevice.pid})');
      _port = await targetDevice.create();
      if (_port == null) {
        debugPrint('[USB] Failed to create port handle');
        _updateStatus(ConnectionStatus.error);
        return false;
      }

      final bool openResult = await _port!.open();
      if (!openResult) {
        debugPrint('[USB] Failed to open USB port');
        _updateStatus(ConnectionStatus.error);
        return false;
      }

      // Configure port parameters for ESP32-S3 high-speed streaming
      await _port!.setDTR(true);
      await _port!.setRTS(true);
      await _port!.setPortParameters(
        baudRate,
        UsbPort.DATABITS_8,
        UsbPort.STOPBITS_1,
        UsbPort.PARITY_NONE,
      );

      _updateStatus(ConnectionStatus.connected);

      // Start listening to raw incoming byte chunks
      _subscription = _port!.inputStream!.listen(
        _onDataReceived,
        onError: (err) {
          debugPrint('[USB] Stream error: $err');
          _updateStatus(ConnectionStatus.error);
          disconnect();
        },
        onDone: () {
          debugPrint('[USB] Stream closed by device');
          _updateStatus(ConnectionStatus.disconnected);
          disconnect();
        },
      );

      debugPrint('[USB] Successfully connected @ $baudRate baud!');
      return true;
    } catch (e) {
      debugPrint('[USB] Exception during connection: $e');
      _updateStatus(ConnectionStatus.error);
      return false;
    }
  }

  /// Process incoming byte stream and reconstruct synchronized frames
  void _onDataReceived(Uint8List chunk) {
    if (chunk.isEmpty) return;

    if (_status != ConnectionStatus.streaming) {
      _updateStatus(ConnectionStatus.streaming);
    }

    _rxBuffer.addAll(chunk);

    // Buffer overflow safeguard (prevents latency & memory bloat)
    if (_rxBuffer.length > 250000) {
      debugPrint('[USB] Buffer overflow guard triggered (${_rxBuffer.length} bytes). Resyncing...');
      _rxBuffer.clear();
      return;
    }

    _parseBuffer();
  }

  /// Frame parser supporting both 6-byte (dual-core) and 4-byte (camera-only) protocols
  void _parseBuffer() {
    while (true) {
      // Need at least 4 bytes to read frame length
      if (_rxBuffer.length < 4) break;

      final int frameLen = _rxBuffer[0] |
          (_rxBuffer[1] << 8) |
          (_rxBuffer[2] << 16) |
          (_rxBuffer[3] << 24);

      // Sanity check length
      if (frameLen < minFrameSize || frameLen > maxFrameSize) {
        // Resynchronize: drop first byte and continue searching
        _rxBuffer.removeAt(0);
        continue;
      }

      // Detect header mode (4-byte vs 6-byte) if not established
      if (_headerMode == null) {
        if (_rxBuffer.length < 6) break; // Need 6 bytes to inspect
        if (_rxBuffer[4] == 0xFF && _rxBuffer[5] == 0xD8) {
          // Camera-only protocol: [4B len][JPEG]
          _headerMode = 4;
        } else {
          // Dual-core protocol: [4B len][2B dist_mm][JPEG]
          _headerMode = 6;
        }
      }

      final int headerSize = _headerMode ?? 6;
      final int totalPacketSize = headerSize + frameLen;

      // Check if full packet has arrived
      if (_rxBuffer.length < totalPacketSize) break;

      int distanceMm = 0;
      int jpegStartIndex = 4;

      if (headerSize == 6) {
        distanceMm = _rxBuffer[4] | (_rxBuffer[5] << 8);
        jpegStartIndex = 6;
      }

      // Verify JPEG start of image marker (0xFF, 0xD8)
      if (_rxBuffer[jpegStartIndex] == 0xFF && _rxBuffer[jpegStartIndex + 1] == 0xD8) {
        final Uint8List jpegBytes = Uint8List.fromList(
          _rxBuffer.sublist(jpegStartIndex, totalPacketSize),
        );

        final frame = StreamFrame(
          imageBytes: jpegBytes,
          distanceMm: distanceMm,
          frameLength: frameLen,
        );

        if (!_frameController.isClosed) {
          _frameController.add(frame);
        }
      } else {
        // Check for misaligned header mode; reset and resync
        _headerMode = null;
      }

      // Remove the consumed packet
      _rxBuffer.removeRange(0, totalPacketSize);
    }
  }

  /// Format a compact ASCII motor command frame for ESP32-S3 haptic actuators.
  static String? formatNavCuePacket(NavDirection direction) {
    if (direction == NavDirection.none) return null;
    return 'NAV:${direction.shortCode}\n';
  }

  /// Dispatch directional motor command to connected ESP32-S3 over USB-OTG
  /// when [transmitOverUsb] is enabled; always returns the formatted packet tag.
  Future<String?> sendNavCueCommand(
    NavDirection direction, {
    bool transmitOverUsb = false,
  }) async {
    final packet = formatNavCuePacket(direction);
    if (packet == null) return null;

    final isUsbOpen = _port != null &&
        (_status == ConnectionStatus.connected ||
            _status == ConnectionStatus.streaming);

    if (transmitOverUsb && isUsbOpen) {
      try {
        await _port!.write(Uint8List.fromList(utf8.encode(packet)));
        return '${packet.trim()} [TX OK]';
      } catch (e) {
        debugPrint('[USB] Failed to write nav command: $e');
        return '${packet.trim()} [TX ERR]';
      }
    }

    return '${packet.trim()} [${isUsbOpen ? "SIM" : "NO-USB"}]';
  }

  /// Send a general newline-terminated command to connected ESP32-S3 hardware
  /// (e.g. `MODE:NAV`, `CALL:RING`, `AI:THINK`). Safely no-ops if disconnected.
  Future<bool> sendCommand(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return false;
    final isUsbOpen = _port != null &&
        (_status == ConnectionStatus.connected ||
            _status == ConnectionStatus.streaming);
    if (!isUsbOpen) return false;
    try {
      await _port!.write(Uint8List.fromList(utf8.encode('$trimmed\n')));
      return true;
    } catch (e) {
      debugPrint('[USB] Failed to send command ($trimmed): $e');
      return false;
    }
  }

  /// Disconnect USB port and cancel streams
  Future<void> disconnect() async {
    try {
      await _subscription?.cancel();
      _subscription = null;

      await _port?.close();
      _port = null;
    } catch (e) {
      debugPrint('[USB] Error closing port: $e');
    } finally {
      _rxBuffer.clear();
      _headerMode = null;
      _updateStatus(ConnectionStatus.disconnected);
    }
  }

  void _updateStatus(ConnectionStatus newStatus) {
    _status = newStatus;
    if (!_statusController.isClosed) {
      _statusController.add(_status);
    }
  }

  void dispose() {
    disconnect();
    _frameController.close();
    _statusController.close();
  }
}
