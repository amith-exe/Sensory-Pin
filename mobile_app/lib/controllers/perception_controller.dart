import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import '../models/app_config.dart';
import '../models/stream_frame.dart';
import '../models/detection_result.dart';
import '../services/usb_stream_service.dart';
import '../services/phone_camera_service.dart';
import '../services/yolo_service.dart';
import '../services/haptic_service.dart';

/// Central state controller orchestrating the perception pipeline,
/// USB OTG streaming, phone camera live YOLO inference, interactive simulator mode,
/// and haptic proximity feedback.
class PerceptionController extends ChangeNotifier {
  final UsbStreamService _usbService = UsbStreamService();
  final PhoneCameraService _cameraService = PhoneCameraService();
  final YoloService _yoloService = YoloService();
  final HapticService _hapticService = HapticService();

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

  StreamSubscription<StreamFrame>? _usbFrameSub;
  StreamSubscription<ConnectionStatus>? _usbStatusSub;
  Timer? _simulatorTimer;

  Future<void>? _initFuture;
  bool _isInferencing = false;
  bool _disposed = false;

  PerceptionController() {
    _initFuture = _initServices();
  }

  Future<void> _initServices() async {
    await _yoloService.initialize();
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
    if (_disposed ||
        _connectionStatus != ConnectionStatus.streaming ||
        _isInferencing) {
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
    _simulatorTimer?.cancel();
    _usbService.dispose();
    _cameraService.dispose();
    _yoloService.dispose();
    super.dispose();
  }
}
