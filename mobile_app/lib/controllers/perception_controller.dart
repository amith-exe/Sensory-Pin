import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/app_config.dart';
import '../models/stream_frame.dart';
import '../models/detection_result.dart';
import '../services/usb_stream_service.dart';
import '../services/phone_camera_service.dart';
import '../services/yolo_service.dart';
import '../services/haptic_service.dart';

/// Central state controller orchestrating the perception pipeline,
/// USB OTG streaming, phone camera fallbacks, and YOLO model execution.
class PerceptionController extends ChangeNotifier {
  final UsbStreamService _usbService = UsbStreamService();
  final PhoneCameraService _cameraService = PhoneCameraService();
  final YoloService _yoloService = YoloService();
  final HapticService _hapticService = HapticService();

  InputSource _inputSource = InputSource.esp32Usb;
  InputSource get inputSource => _inputSource;

  YoloModelType get activeModel => _yoloService.activeModel;

  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  ConnectionStatus get connectionStatus => _connectionStatus;

  StreamFrame? _latestFrame;
  StreamFrame? get latestFrame => _latestFrame;

  int _latestDistanceMm = 0;
  int get latestDistanceMm => _latestDistanceMm;
  double get latestDistanceCm => _latestDistanceMm > 0 ? _latestDistanceMm / 10.0 : 0.0;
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

  StreamSubscription<StreamFrame>? _usbFrameSub;
  StreamSubscription<ConnectionStatus>? _usbStatusSub;
  Timer? _cameraInferenceTimer;

  PerceptionController() {
    _initServices();
  }

  Future<void> _initServices() async {
    await _yoloService.initialize();
  }

  /// Change active YOLO model (YOLOv8n vs YOLO26n)
  Future<void> setYoloModel(YoloModelType model) async {
    await _yoloService.switchModel(model);
    notifyListeners();
  }

  /// Switch input source between ESP32-S3 USB stream and Phone camera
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

  /// Toggle between front and back camera (when in phone camera mode)
  Future<void> flipCamera() async {
    if (_inputSource == InputSource.phoneCamera) {
      await _cameraService.switchCamera();
      notifyListeners();
    }
  }

  /// Toggle haptics feedback
  void toggleHaptics() {
    _hapticService.enabled = !_hapticService.enabled;
    notifyListeners();
  }

  /// Start the perception engine
  Future<bool> startPerception() async {
    _errorMessage = null;
    _frameCount = 0;
    _fpsStartTime = DateTime.now();

    if (_inputSource == InputSource.esp32Usb) {
      return await _startUsbPerception();
    } else {
      return await _startCameraPerception();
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
      _errorMessage = "Could not connect to ESP32-S3. Please ensure USB-OTG cable is connected.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _usbFrameSub = _usbService.frameStream.listen((frame) async {
      _latestFrame = frame;
      _latestDistanceMm = frame.distanceMm;

      // Update FPS counter
      _updateFps();

      // Run YOLO object detection
      _detections = await _yoloService.detectObjects(
        imageBytes: frame.imageBytes,
        currentDistanceMm: frame.distanceMm,
      );

      // Trigger haptic alert if in critical zone
      _hapticService.triggerAlert(alertLevel);

      notifyListeners();
    });

    return true;
  }

  /// Start phone camera perception
  Future<bool> _startCameraPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    final bool initialized = await _cameraService.initialize();
    if (!initialized) {
      _errorMessage = "Camera permission denied or no camera device available.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _connectionStatus = ConnectionStatus.streaming;
    notifyListeners();

    // Run inference loop on camera frames
    _cameraInferenceTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) async {
      if (_connectionStatus != ConnectionStatus.streaming) return;

      _updateFps();

      // Simulated mock distance for camera testing (cycles between 40cm and 180cm)
      final int simulatedDist = 400 + ((DateTime.now().millisecondsSinceEpoch ~/ 100) % 1500);
      _latestDistanceMm = simulatedDist;

      // Run YOLO detection
      _detections = await _yoloService.detectObjects(
        imageBytes: Uint8List(0),
        currentDistanceMm: simulatedDist,
      );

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

    _cameraInferenceTimer?.cancel();
    _cameraInferenceTimer = null;

    if (_inputSource == InputSource.esp32Usb) {
      await _usbService.disconnect();
    } else {
      await _cameraService.dispose();
    }

    _connectionStatus = ConnectionStatus.disconnected;
    _latestFrame = null;
    _latestDistanceMm = 0;
    _detections = [];
    _currentFps = 0.0;
    notifyListeners();
  }

  bool _disposed = false;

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
    _cameraInferenceTimer?.cancel();
    _usbService.dispose();
    _cameraService.dispose();
    super.dispose();
  }
}
