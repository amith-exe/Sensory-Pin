import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../models/app_config.dart';
import '../models/stream_frame.dart';
import '../models/detection_result.dart';
import '../models/nav_cue.dart';
import '../services/usb_stream_service.dart';
import '../services/phone_camera_service.dart';
import '../services/yolo_service.dart';
import '../services/haptic_service.dart';
import '../services/nav_notification_service.dart';

/// Central state controller orchestrating the perception pipeline,
/// USB OTG streaming, phone camera live YOLO inference, interactive simulator mode,
/// silent Maps navigation cue capture, and directional haptic feedback.
class PerceptionController extends ChangeNotifier {
  final UsbStreamService _usbService = UsbStreamService();
  final PhoneCameraService _cameraService = PhoneCameraService();
  final YoloService _yoloService = YoloService();
  final HapticService _hapticService = HapticService();
  final NavNotificationService _navService = NavNotificationService();

  InputSource _inputSource = InputSource.esp32Usb;
  InputSource get inputSource => _inputSource;

  YoloModelType get activeModel => _yoloService.activeModel;
  bool get isModelLoaded => _yoloService.isModelLoaded;

  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  ConnectionStatus get connectionStatus => _connectionStatus;

  StreamFrame? _latestFrame;
  StreamFrame? get latestFrame => _latestFrame;

  int _latestDistanceMm = 0;
  int get latestDistanceMm => _latestDistanceMm;
  double get latestDistanceCm =>
      _latestDistanceMm > 0 ? _latestDistanceMm / 10.0 : 0.0;
  AlertLevel get alertLevel => AlertLevel.fromDistanceMm(_latestDistanceMm);

  List<DetectionResult> _detections = [];
  List<DetectionResult> get detections => List.unmodifiable(_detections);

  double _currentFps = 0.0;
  double get currentFps => _currentFps;

  int _frameCount = 0;
  DateTime _fpsStartTime = DateTime.now();

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool get isRunning =>
      _connectionStatus == ConnectionStatus.streaming ||
      _connectionStatus == ConnectionStatus.connected;

  bool get hapticsEnabled => _hapticService.enabled;

  PhoneCameraService get cameraService => _cameraService;

  // Simulator Mode controls
  double _simulatedDistanceCm = 150.0;
  double get simulatedDistanceCm => _simulatedDistanceCm;

  bool _autoWalk = false;
  bool get autoWalk => _autoWalk;
  double _walkDelta = -4.0; // Decreasing distance simulates walking toward obstacle

  // Silent Maps Navigation Haptics (Developer State)
  bool _navCueEnabled = true;
  bool get navCueEnabled => _navCueEnabled;

  bool _hasNavNotificationAccess = false;
  bool get hasNavNotificationAccess => _hasNavNotificationAccess;

  bool _esp32NavTxEnabled = false;
  bool get esp32NavTxEnabled => _esp32NavTxEnabled;

  NavCue? _latestNavCue;
  NavCue? get latestNavCue => _latestNavCue;

  String? _lastMotorPacketPreview;
  String? get lastMotorPacketPreview => _lastMotorPacketPreview;

  String get lastHapticStatus => _hapticService.lastArbitrationNote;

  String? _lastFiredNavKey;
  int? _lastFiredDistanceMeters;
  DateTime _lastFiredNavTime = DateTime.fromMillisecondsSinceEpoch(0);

  StreamSubscription<StreamFrame>? _usbFrameSub;
  StreamSubscription<ConnectionStatus>? _usbStatusSub;
  StreamSubscription<NavCue>? _navCueSub;
  StreamSubscription<void>? _navClearedSub;
  Timer? _simulatorTimer;

  Future<void>? _initFuture;
  bool _isInferencing = false;
  bool _disposed = false;
  Completer<Uint8List?>? _jpegSnapshotCompleter;

  PerceptionController() {
    _initFuture = _initServices();
  }

  Future<void> _initServices() async {
    _navCueSub = _navService.cueStream.listen(_onNavCueReceived);
    _navClearedSub = _navService.clearedStream.listen((_) {
      _latestNavCue = null;
      _lastFiredNavKey = null;
      _lastFiredDistanceMeters = null;
      notifyListeners();
    });
    await _navService.startListening();
    await _yoloService.initialize();
    await refreshNavPermission();
    notifyListeners();
  }

  /// Change active YOLO model (YOLOv8n vs YOLO26n)
  Future<void> setYoloModel(YoloModelType model) async {
    await (_initFuture ?? Future.value());
    await _yoloService.switchModel(model);
    notifyListeners();
  }

  /// Switch input source between ESP32-S3 USB, Phone camera, and Simulator
  Future<void> setInputSource(InputSource source) async {
    if (_inputSource == source) return;

    final bool wasRunning = isRunning;
    if (wasRunning) {
      await stopPerception();
    }

    _inputSource = source;
    notifyListeners();

    if (wasRunning) {
      await startPerception();
    }
  }

  /// Toggle between front and back camera (when camera is active)
  Future<void> flipCamera() async {
    if (_inputSource == InputSource.phoneCamera ||
        _inputSource == InputSource.simulator) {
      _detections = [];
      notifyListeners();
      await _cameraService.switchCamera();
      notifyListeners();
    }
  }

  /// Set simulated distance from UI slider
  void setSimulatedDistanceCm(double cm) {
    _simulatedDistanceCm = cm.clamp(10.0, 350.0);
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    _hapticService.triggerAlert(alertLevel);
    notifyListeners();
  }

  /// Toggle automated obstacle approach / retreat oscillation
  void toggleAutoWalk() {
    _autoWalk = !_autoWalk;
    notifyListeners();
  }

  /// Quick distance preset for testing alerts
  void setDistancePreset(double cm) {
    _autoWalk = false;
    setSimulatedDistanceCm(cm);
  }

  /// Toggle haptics feedback
  void toggleHaptics() {
    _hapticService.enabled = !_hapticService.enabled;
    notifyListeners();
  }

  /// Toggle silent background Maps navigation cue capture
  Future<void> toggleNavCues() async {
    _navCueEnabled = !_navCueEnabled;
    if (!_navCueEnabled) {
      _latestNavCue = null;
    } else {
      await _navService.startListening();
      await refreshNavPermission();
    }
    notifyListeners();
  }

  /// Toggle opt-in ESP32-S3 USB motor command TX forwarding
  void toggleEsp32NavTx() {
    _esp32NavTxEnabled = !_esp32NavTxEnabled;
    notifyListeners();
  }

  /// Check Android Notification Access permission status and sync cached cue
  Future<void> refreshNavPermission() async {
    _hasNavNotificationAccess = await _navService.isNotificationAccessGranted();
    if (_hasNavNotificationAccess && _navCueEnabled && _latestNavCue == null) {
      final cached = await _navService.getLatestNavCue();
      if (cached != null) {
        _latestNavCue = cached;
      }
    }
    notifyListeners();
  }

  /// Open Android Notification Access system settings
  Future<void> openNavPermissionSettings() async {
    await _navService.openNotificationAccessSettings();
  }

  /// Developer helper: directly trigger a directional cue pattern + motor packet
  Future<void> triggerDeveloperNavCue(NavDirection direction) async {
    if (direction == NavDirection.none) return;
    final cue = NavCue(
      direction: direction,
      rawTitle: 'Developer Test',
      rawText: '${direction.label} (${direction.tactilePatternDesc})',
      sourcePackage: 'dev.simulator',
      timestamp: DateTime.now(),
      isSimulated: true,
    );
    _latestNavCue = cue;
    notifyListeners();
    final packetFuture = _usbService.sendNavCueCommand(
      direction,
      transmitOverUsb: _esp32NavTxEnabled,
    );
    final hapticFuture = _hapticService.triggerNavCue(direction, force: true);
    _lastMotorPacketPreview = await packetFuture;
    notifyListeners();
    await hapticFuture;
    notifyListeners();
  }

  /// Developer helper: feed realistic Maps notification text through the live parser
  Future<void> simulateMapsNotificationText(
    String text, {
    String title = 'Google Maps (Dev)',
  }) async {
    final cue = _navService.parseDeveloperInstruction(text, title: title);
    if (cue == null) {
      _lastMotorPacketPreview = 'IGNORED (no directional keyword)';
      notifyListeners();
      return;
    }
    await _onNavCueReceived(cue);
  }

  Future<void> _onNavCueReceived(NavCue cue) async {
    if (_disposed || !_navCueEnabled) return;

    _latestNavCue = cue;
    notifyListeners();
    final shouldFire = cue.isSimulated || _shouldFireNavCue(cue);
    if (shouldFire) {
      _lastFiredNavKey = cue.normalizedManeuverKey;
      _lastFiredDistanceMeters = cue.distanceMeters;
      _lastFiredNavTime = DateTime.now();

      final packetFuture = _usbService.sendNavCueCommand(
        cue.direction,
        transmitOverUsb: _esp32NavTxEnabled,
      );
      final hapticFuture = _hapticService.triggerNavCue(
        cue.direction,
        force: cue.isSimulated,
      );
      _lastMotorPacketPreview = await packetFuture;
      notifyListeners();
      await hapticFuture;
    }
    notifyListeners();
  }

  bool _shouldFireNavCue(NavCue cue) {
    if (_lastFiredNavKey != cue.normalizedManeuverKey) {
      return true;
    }
    if (cue.direction != NavDirection.arrived &&
        cue.distanceMeters != null &&
        cue.distanceMeters! <= 25 &&
        (_lastFiredDistanceMeters == null || _lastFiredDistanceMeters! > 25)) {
      return true;
    }
    final elapsedSec = DateTime.now().difference(_lastFiredNavTime).inSeconds;
    if (cue.direction != NavDirection.arrived &&
        cue.distanceMeters != null &&
        cue.distanceMeters! <= 50 &&
        elapsedSec >= 12) {
      return true;
    }
    return false;
  }

  /// Start the perception engine
  Future<bool> startPerception() async {
    await (_initFuture ?? Future.value());

    _errorMessage = null;
    _detections = [];
    _latestDistanceMm = 0;
    _frameCount = 0;
    _fpsStartTime = DateTime.now();
    _isInferencing = false;

    if (_inputSource == InputSource.esp32Usb) {
      return await _startUsbPerception();
    } else if (_inputSource == InputSource.phoneCamera) {
      return await _startCameraPerception();
    } else {
      return await _startSimulatorPerception();
    }
  }

  /// Start USB streaming perception from ESP32-S3
  Future<bool> _startUsbPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    _usbStatusSub = _usbService.statusStream.listen((status) {
      _connectionStatus = status;
      notifyListeners();
    });

    final bool connected = await _usbService.connect();
    if (!connected) {
      _errorMessage =
          "Could not connect to ESP32-S3. Please ensure USB-OTG cable is connected.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _usbFrameSub = _usbService.frameStream.listen((frame) {
      _latestFrame = frame;
      _latestDistanceMm = frame.distanceMm;
      _hapticService.triggerAlert(alertLevel);

      if (!_isInferencing) {
        _runUsbJpegInference(frame.imageBytes, frame.distanceMm);
      } else {
        notifyListeners();
      }
    });

    return true;
  }

  Future<void> _runUsbJpegInference(Uint8List jpegBytes, int distanceMm) async {
    _isInferencing = true;
    try {
      final results = await _yoloService.detectFromJpeg(
        jpegBytes,
        currentDistanceMm: distanceMm,
      );
      if (!_disposed && _connectionStatus == ConnectionStatus.streaming) {
        _detections = results;
        _updateFps();
        notifyListeners();
      }
    } finally {
      _isInferencing = false;
    }
  }

  /// Start phone camera perception with real on-device ONNX YOLO inference
  Future<bool> _startCameraPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    final bool initialized = await _cameraService.initialize();
    if (!initialized) {
      _errorMessage =
          "Camera permission denied or no camera device available.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _latestDistanceMm = 0; // Camera-only mode has no physical LiDAR sensor
    _connectionStatus = ConnectionStatus.streaming;
    notifyListeners();

    await _cameraService.startImageStream(_onCameraFrame);
    return true;
  }

  void _onCameraFrame(CameraImage image) {
    if (_disposed || _connectionStatus != ConnectionStatus.streaming) {
      return;
    }

    // Fulfill on-demand JPEG snapshot request without interrupting YOLO/camera
    final pendingSnapshot = _jpegSnapshotCompleter;
    if (pendingSnapshot != null && !pendingSnapshot.isCompleted) {
      _jpegSnapshotCompleter = null;
      _encodeCameraImageToJpeg(
        image,
        rotationDegrees: _cameraService.getInferenceRotationDegrees(),
        mirrorHorizontal: _cameraService.isFrontCamera,
      ).then((bytes) {
        if (!pendingSnapshot.isCompleted) pendingSnapshot.complete(bytes);
      }).catchError((_) {
        if (!pendingSnapshot.isCompleted) pendingSnapshot.complete(null);
      });
    }

    if (_isInferencing) {
      return;
    }

    _isInferencing = true;
    final int rotationDegrees = _cameraService.getInferenceRotationDegrees();
    final bool mirrorHorizontal = _cameraService.isFrontCamera;
    final int? distanceMm =
        _inputSource == InputSource.simulator ? _latestDistanceMm : null;

    _yoloService
        .detectFromCameraImage(
      image,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
      currentDistanceMm: distanceMm,
    )
        .then((results) {
      if (!_disposed && _connectionStatus == ConnectionStatus.streaming) {
        _detections = results;
        _updateFps();
        notifyListeners();
      }
    }).whenComplete(() {
      _isInferencing = false;
    });
  }

  /// Start interactive hardware simulator mode (NO ESP32 hardware required)
  Future<bool> _startSimulatorPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    // Use real device camera + real YOLO if available; synthetic grid fallback otherwise
    await _cameraService.initialize();

    _connectionStatus = ConnectionStatus.streaming;
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    notifyListeners();

    if (_cameraService.isInitialized) {
      await _cameraService.startImageStream(_onCameraFrame);
    }

    // Run distance telemetry / auto-walk at 15 Hz matching VL53L5CX sampling rate
    _simulatorTimer =
        Timer.periodic(const Duration(milliseconds: 66), (timer) {
      if (_connectionStatus != ConnectionStatus.streaming) return;

      if (_autoWalk) {
        _simulatedDistanceCm += _walkDelta;
        if (_simulatedDistanceCm <= 20.0) {
          _simulatedDistanceCm = 20.0;
          _walkDelta = 4.0; // Walk backward
        } else if (_simulatedDistanceCm >= 260.0) {
          _simulatedDistanceCm = 260.0;
          _walkDelta = -4.0; // Walk forward toward obstacle
        }
        _latestDistanceMm = (_simulatedDistanceCm * 10).round();
      }

      if (!_cameraService.isInitialized) {
        _updateFps();
        _detections =
            _yoloService.generateSimulatorFallbackDetections(_latestDistanceMm);
      }

      _hapticService.triggerAlert(alertLevel);
      notifyListeners();
    });

    return true;
  }

  /// Capture a single JPEG snapshot from the currently active source
  /// without interrupting continuous camera, USB, or YOLO processing.
  Future<Uint8List?> captureLatestJpeg() async {
    if (_inputSource == InputSource.esp32Usb) {
      final frame = _latestFrame;
      if (frame == null || frame.imageBytes.isEmpty) return null;
      return Uint8List.fromList(frame.imageBytes);
    }

    if (!_cameraService.isInitialized ||
        _connectionStatus != ConnectionStatus.streaming) {
      return null;
    }

    if (_jpegSnapshotCompleter != null &&
        !_jpegSnapshotCompleter!.isCompleted) {
      return _jpegSnapshotCompleter!.future;
    }

    final completer = Completer<Uint8List?>();
    _jpegSnapshotCompleter = completer;

    return completer.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        if (_jpegSnapshotCompleter == completer) {
          _jpegSnapshotCompleter = null;
        }
        return null;
      },
    );
  }

  Future<Uint8List?> _encodeCameraImageToJpeg(
    CameraImage image, {
    required int rotationDegrees,
    required bool mirrorHorizontal,
  }) {
    if (image.planes.length < 3) return Future.value(null);
    // Copy plane bytes synchronously before CameraX recycles the frame.
    final payload = _YuvSnapshotPayload(
      width: image.width,
      height: image.height,
      yBytes: Uint8List.fromList(image.planes[0].bytes),
      uBytes: Uint8List.fromList(image.planes[1].bytes),
      vBytes: Uint8List.fromList(image.planes[2].bytes),
      yRowStride: image.planes[0].bytesPerRow,
      uvRowStride: image.planes[1].bytesPerRow,
      uvPixelStride: image.planes[1].bytesPerPixel ?? 1,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
    );
    return compute(_yuv420ToJpegIsolate, payload);
  }

  void _updateFps() {
    _frameCount++;
    final duration = DateTime.now().difference(_fpsStartTime).inMilliseconds;
    if (duration >= 500) {
      _currentFps = (_frameCount * 1000.0) / duration;
      _frameCount = 0;
      _fpsStartTime = DateTime.now();
    }
  }

  /// Stop the perception engine and disconnect hardware
  Future<void> stopPerception() async {
    await _usbFrameSub?.cancel();
    _usbFrameSub = null;
    await _usbStatusSub?.cancel();
    _usbStatusSub = null;

    _simulatorTimer?.cancel();
    _simulatorTimer = null;

    if (_inputSource == InputSource.esp32Usb) {
      await _usbService.disconnect();
    } else {
      await _cameraService.dispose();
    }

    _isInferencing = false;
    _connectionStatus = ConnectionStatus.disconnected;
    _latestFrame = null;
    _latestDistanceMm = 0;
    _detections = [];
    _currentFps = 0.0;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _usbFrameSub?.cancel();
    _usbStatusSub?.cancel();
    _navCueSub?.cancel();
    _navClearedSub?.cancel();
    _simulatorTimer?.cancel();
    _navService.dispose();
    _usbService.dispose();
    _cameraService.dispose();
    _yoloService.dispose();
    super.dispose();
  }
}

class _YuvSnapshotPayload {
  final int width;
  final int height;
  final Uint8List yBytes;
  final Uint8List uBytes;
  final Uint8List vBytes;
  final int yRowStride;
  final int uvRowStride;
  final int uvPixelStride;
  final int rotationDegrees;
  final bool mirrorHorizontal;

  const _YuvSnapshotPayload({
    required this.width,
    required this.height,
    required this.yBytes,
    required this.uBytes,
    required this.vBytes,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotationDegrees,
    required this.mirrorHorizontal,
  });
}

Uint8List _yuv420ToJpegIsolate(_YuvSnapshotPayload p) {
  final rgb = img.Image(width: p.width, height: p.height);
  for (int y = 0; y < p.height; y++) {
    final int yRowOffset = y * p.yRowStride;
    final int uvRowOffset = (y >> 1) * p.uvRowStride;
    for (int x = 0; x < p.width; x++) {
      final int yVal = p.yBytes[yRowOffset + x];
      final int uvIdx = uvRowOffset + (x >> 1) * p.uvPixelStride;
      final int uVal = p.uBytes[uvIdx] - 128;
      final int vVal = p.vBytes[uvIdx] - 128;

      final int r = (yVal + (1.370705 * vVal)).round().clamp(0, 255);
      final int g = (yVal - (0.337633 * uVal) - (0.698001 * vVal))
          .round()
          .clamp(0, 255);
      final int b = (yVal + (1.732446 * uVal)).round().clamp(0, 255);
      rgb.setPixelRgb(x, y, r, g, b);
    }
  }

  img.Image oriented = rgb;
  if (p.rotationDegrees != 0) {
    oriented = img.copyRotate(oriented, angle: p.rotationDegrees);
  }
  if (p.mirrorHorizontal) {
    oriented = img.flipHorizontal(oriented);
  }
  if (oriented.width > 512 || oriented.height > 512) {
    oriented = oriented.width >= oriented.height
        ? img.copyResize(oriented, width: 512)
        : img.copyResize(oriented, height: 512);
  }
  return Uint8List.fromList(img.encodeJpg(oriented, quality: 70));
}
