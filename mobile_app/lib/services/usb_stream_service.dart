import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:usb_serial/usb_serial.dart';
import '../models/stream_frame.dart';
import '../models/app_config.dart';

/// Service responsible for finding, connecting to, and streaming data from the
/// ESP32-S3 microcontroller via USB-C OTG cable using the 6-byte dual-core protocol.
///
/// Also implements the standardized, future-ready bi-directional ASCII command
/// contract (`NAV:*`, `OBS:*`, `CALL:*`, `MODE:*`, `OLED:*`, `SOS:*`, and
/// non-breaking inbound `BTN:*` switch frames) so upcoming firmware revisions
/// (`#11`) plug in with zero mobile app changes.
class UsbStreamService {
  UsbPort? _port;
  StreamSubscription<Uint8List>? _subscription;

  final StreamController<StreamFrame> _frameController =
      StreamController<StreamFrame>.broadcast();
  Stream<StreamFrame> get frameStream => _frameController.stream;

  final StreamController<ConnectionStatus> _statusController =
      StreamController<ConnectionStatus>.broadcast();
  Stream<ConnectionStatus> get statusStream => _statusController.stream;

  final StreamController<HardwareSwitchEvent> _switchEventController =
      StreamController<HardwareSwitchEvent>.broadcast();
  Stream<HardwareSwitchEvent> get switchEventStream =>
      _switchEventController.stream;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  ConnectionStatus get status => _status;

  final List<int> _rxBuffer = [];
  static const int minFrameSize = 1000;
  static const int maxFrameSize = 150000;
  static const int maxRecentTxCommands = 15;

  int? _headerMode; // 6 for dual-core (with LiDAR), 4 for camera-only

  final List<String> _recentTxCommands = [];
  List<String> get recentTxCommands => List.unmodifiable(_recentTxCommands);

  String _lastOledStatus = 'SENSORY-PIN READY';
  String get lastOledStatus => _lastOledStatus;

  /// Scan for connected USB devices.
  Future<List<UsbDevice>> getAvailableDevices() async {
    try {
      return await UsbSerial.listDevices();
    } catch (e) {
      debugPrint('[USB] Error listing devices: $e');
      return [];
    }
  }

  /// Connect to ESP32-S3 via USB Serial.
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

      debugPrint(
        '[USB] Connecting to ${targetDevice.deviceName} '
        '(VID: ${targetDevice.vid}, PID: ${targetDevice.pid})',
      );
      _port = await targetDevice.create();
      if (_port == null) {
        _updateStatus(ConnectionStatus.error);
        return false;
      }

      final bool openResult = await _port!.open();
      if (!openResult) {
        _updateStatus(ConnectionStatus.error);
        return false;
      }

      await _port!.setDTR(true);
      await _port!.setRTS(true);
      await _port!.setPortParameters(
        baudRate,
        UsbPort.DATABITS_8,
        UsbPort.STOPBITS_1,
        UsbPort.PARITY_NONE,
      );

      _updateStatus(ConnectionStatus.connected);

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

  /// Exposed helper for unit testing the binary + `BTN:*` stream parser.
  @visibleForTesting
  void ingestBytesForTest(Uint8List chunk) => _onDataReceived(chunk);

  /// Process incoming byte stream and reconstruct synchronized frames
  /// without letting `BTN:*` ASCII control events break JPEG sync.
  void _onDataReceived(Uint8List chunk) {
    if (chunk.isEmpty) return;

    if (_status != ConnectionStatus.streaming) {
      _updateStatus(ConnectionStatus.streaming);
    }

    _rxBuffer.addAll(chunk);

    if (_rxBuffer.length > 250000) {
      debugPrint(
        '[USB] Buffer overflow guard triggered (${_rxBuffer.length} bytes). Resyncing...',
      );
      _rxBuffer.clear();
      return;
    }

    _parseBuffer();
  }

  /// Parse an explicit `BTN:<EVENT>\n` frame at index 0 of `_rxBuffer`.
  /// Returns true if a control frame was recognized and consumed.
  bool _tryConsumeSwitchFrame() {
    if (_rxBuffer.length < 5) return false;
    // Exact 4-byte ASCII prefix 'B' 'T' 'N' ':'
    if (_rxBuffer[0] != 0x42 ||
        _rxBuffer[1] != 0x54 ||
        _rxBuffer[2] != 0x4E ||
        _rxBuffer[3] != 0x3A) {
      return false;
    }
    final maxScan = _rxBuffer.length < 32 ? _rxBuffer.length : 32;
    int newlineIdx = -1;
    for (int i = 4; i < maxScan; i++) {
      final b = _rxBuffer[i];
      if (b == 0x0A || b == 0x0D) {
        newlineIdx = i;
        break;
      }
      // Reject non-printable ASCII immediately so random binary data never matches
      if (b < 0x20 || b > 0x7E) {
        return false;
      }
    }
    if (newlineIdx == -1) return false;

    final rawLine = utf8.decode(_rxBuffer.sublist(0, newlineIdx), allowMalformed: true);
    int consumeEnd = newlineIdx + 1;
    if (consumeEnd < _rxBuffer.length &&
        (_rxBuffer[consumeEnd] == 0x0A || _rxBuffer[consumeEnd] == 0x0D) &&
        _rxBuffer[consumeEnd] != _rxBuffer[newlineIdx]) {
      consumeEnd++;
    }
    _rxBuffer.removeRange(0, consumeEnd);

    final event = HardwareSwitchEvent.fromWireToken(rawLine);
    if (event != null && !_switchEventController.isClosed) {
      _switchEventController.add(event);
    }
    return true;
  }

  /// Frame parser supporting 6-byte (dual-core), 4-byte (camera-only), and
  /// unambiguous newline-terminated `BTN:*` control packets.
  void _parseBuffer() {
    while (true) {
      if (_rxBuffer.length < 4) break;

      final int frameLen = _rxBuffer[0] |
          (_rxBuffer[1] << 8) |
          (_rxBuffer[2] << 16) |
          (_rxBuffer[3] << 24);

      if (frameLen < minFrameSize || frameLen > maxFrameSize) {
        // Check if this is an unambiguous inbound BTN:* switch event frame
        if (_tryConsumeSwitchFrame()) {
          continue;
        }
        // If prefix looks like incomplete "BTN:" wait for newline before dropping
        if (_rxBuffer.length < 32 &&
            _rxBuffer[0] == 0x42 &&
            _rxBuffer[1] == 0x54 &&
            _rxBuffer[2] == 0x4E &&
            _rxBuffer[3] == 0x3A) {
          break;
        }
        _rxBuffer.removeAt(0);
        continue;
      }

      if (_headerMode == null) {
        if (_rxBuffer.length < 6) break;
        if (_rxBuffer[4] == 0xFF && _rxBuffer[5] == 0xD8) {
          _headerMode = 4;
        } else {
          _headerMode = 6;
        }
      }

      final int headerSize = _headerMode ?? 6;
      final int totalPacketSize = headerSize + frameLen;

      if (_rxBuffer.length < totalPacketSize) break;

      int distanceMm = 0;
      int jpegStartIndex = 4;

      if (headerSize == 6) {
        distanceMm = _rxBuffer[4] | (_rxBuffer[5] << 8);
        jpegStartIndex = 6;
      }

      if (_rxBuffer[jpegStartIndex] == 0xFF &&
          _rxBuffer[jpegStartIndex + 1] == 0xD8) {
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
        _rxBuffer.removeRange(0, totalPacketSize);
      } else {
        _headerMode = null;
        _rxBuffer.removeAt(0);
      }
    }
  }

  /// Format a compact ASCII motor command frame for ESP32-S3 haptic actuators.
  static String? formatNavCuePacket(NavDirection direction) {
    if (direction == NavDirection.none) return null;
    return 'NAV:${direction.shortCode}\n';
  }

  /// Format spatial obstacle zone command (`OBS:<L|C|R>:<DANGER|CAUTION|SAFE>`).
  static String formatObstacleZonePacket(String zone, AlertLevel level) {
    final normalizedZone = switch (zone.toUpperCase()) {
      'L' || 'LEFT' => 'L',
      'R' || 'RIGHT' => 'R',
      _ => 'C',
    };
    final levelCode = switch (level) {
      AlertLevel.danger => 'DANGER',
      AlertLevel.caution => 'CAUTION',
      AlertLevel.safe => 'SAFE',
      AlertLevel.unknown => 'CLEAR',
    };
    return 'OBS:$normalizedZone:$levelCode';
  }

  /// Format call-state command (`CALL:RING`, `CALL:ACTIVE`, `CALL:IDLE`).
  static String formatCallStatePacket(String state) =>
      'CALL:${state.trim().toUpperCase()}';

  /// Format active disability/mode sync command (`MODE:NAV`, `MODE:DB`, `MODE:HOH`).
  static String formatModeSyncPacket(DisabilityType disabilityType) =>
      switch (disabilityType) {
        DisabilityType.blindLowVision => 'MODE:NAV',
        DisabilityType.deafBlind => 'MODE:DB',
        DisabilityType.hardOfHearingDeaf => 'MODE:HOH',
      };

  /// Format compact 1-line OLED status (max 21 chars for 0.96" 128x64 display).
  static String formatOledStatusPacket(String line) {
    final sanitized = line
        .replaceAll(RegExp(r'[\r\n]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final clipped =
        sanitized.length > 21 ? sanitized.substring(0, 21) : sanitized;
    return 'OLED:$clipped';
  }

  /// Format SOS command (`SOS:ON` / `SOS:OFF`).
  static String formatSosPacket(bool active) => active ? 'SOS:ON' : 'SOS:OFF';

  void _recordTx(String cmd, {required bool sentOverUsb}) {
    final entry = sentOverUsb ? '$cmd [TX]' : '$cmd [SIM]';
    _recentTxCommands.insert(0, entry);
    if (_recentTxCommands.length > maxRecentTxCommands) {
      _recentTxCommands.removeRange(
        maxRecentTxCommands,
        _recentTxCommands.length,
      );
    }
  }

  bool get _isUsbOpen =>
      _port != null &&
      (_status == ConnectionStatus.connected ||
          _status == ConnectionStatus.streaming);

  /// Dispatch directional motor command to connected ESP32-S3 over USB-OTG.
  Future<String?> sendNavCueCommand(
    NavDirection direction, {
    bool transmitOverUsb = false,
  }) async {
    final packet = formatNavCuePacket(direction);
    if (packet == null) return null;

    if (transmitOverUsb && _isUsbOpen) {
      try {
        await _port!.write(Uint8List.fromList(utf8.encode(packet)));
        _recordTx(packet.trim(), sentOverUsb: true);
        return '${packet.trim()} [TX OK]';
      } catch (e) {
        debugPrint('[USB] Failed to write nav command: $e');
        return '${packet.trim()} [TX ERR]';
      }
    }

    _recordTx(packet.trim(), sentOverUsb: false);
    return '${packet.trim()} [${_isUsbOpen ? "SIM" : "NO-USB"}]';
  }

  Future<bool> sendObstacleZone(String zone, AlertLevel level) =>
      sendCommand(formatObstacleZonePacket(zone, level));

  Future<bool> sendCallState(String state) =>
      sendCommand(formatCallStatePacket(state));

  Future<bool> sendModeSync(DisabilityType disabilityType) =>
      sendCommand(formatModeSyncPacket(disabilityType));

  Future<bool> sendOledStatus(String line) {
    final packet = formatOledStatusPacket(line);
    _lastOledStatus = packet.substring(5);
    return sendCommand(packet);
  }

  Future<bool> sendSosAlert(bool active) => sendCommand(formatSosPacket(active));

  /// Send a general newline-terminated command to connected ESP32-S3 hardware.
  /// Records commands into [recentTxCommands] for DEV Virtual OLED/TX inspection.
  Future<bool> sendCommand(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return false;
    if (!_isUsbOpen) {
      _recordTx(trimmed, sentOverUsb: false);
      return false;
    }
    try {
      await _port!.write(Uint8List.fromList(utf8.encode('$trimmed\n')));
      _recordTx(trimmed, sentOverUsb: true);
      return true;
    } catch (e) {
      debugPrint('[USB] Failed to send command ($trimmed): $e');
      return false;
    }
  }

  /// Disconnect USB port and cancel streams.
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
    _switchEventController.close();
  }
}
