import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';
import '../models/detection_result.dart';

/// Service managing YOLOv8n and YOLO26n on-device ONNX Runtime models,
/// label loading, native inference dispatch, and spatial LiDAR distance association.
class YoloService {
  static const MethodChannel _channel =
      MethodChannel('com.sensorypin.sensory_pin_app/yolo');

  YoloModelType _activeModel = YoloModelType.yolov8n;
  YoloModelType get activeModel => _activeModel;

  List<String> _labels = [];
  List<String> get labels => _labels;

  bool _isModelLoaded = false;
  bool get isModelLoaded => _isModelLoaded;

  double confidenceThreshold = 0.40;
  double iouThreshold = 0.45;

  /// Initialize COCO labels and load the active ONNX model on Android native runtime
  Future<void> initialize() async {
    try {
      final labelsData =
          await rootBundle.loadString('assets/labels/coco_labels.txt');
      _labels = labelsData
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      debugPrint('[YOLO] Loaded ${_labels.length} class labels from assets');
    } catch (e) {
      debugPrint(
          '[YOLO] Error reading coco_labels.txt, falling back to built-in list: $e');
      _labels = _defaultCocoLabels;
    }

    await _loadNativeModel(_activeModel);
  }

  Future<void> _loadNativeModel(YoloModelType model) async {
    try {
      final loaded = await _channel.invokeMethod<bool>('loadModel', {
        'modelCode': model.code,
      });
      _isModelLoaded = loaded ?? false;
      debugPrint('[YOLO] Native ONNX model ${model.code} loaded: $_isModelLoaded');
    } on MissingPluginException {
      // Expected in Dart/widget tests or desktop targets without Android channel
      _isModelLoaded = false;
      debugPrint('[YOLO] Native ONNX channel unavailable in current environment');
    } catch (e) {
      _isModelLoaded = false;
      debugPrint('[YOLO] Failed to load native ONNX model ${model.code}: $e');
    }
  }

  /// Switch between YOLOv8n and YOLO26n
  Future<void> switchModel(YoloModelType newModel) async {
    if (_activeModel == newModel && _isModelLoaded) return;
    _activeModel = newModel;
    await _loadNativeModel(newModel);
    debugPrint('[YOLO] Active model switched to: ${_activeModel.name}');
  }

  /// Run real on-device YOLO detection on a live CameraImage (YUV_420_888)
  Future<List<DetectionResult>> detectFromCameraImage(
    CameraImage image, {
    required int rotationDegrees,
    required bool mirrorHorizontal,
    int? currentDistanceMm,
  }) async {
    if (!_isModelLoaded || image.planes.length < 3) return [];

    try {
      final yPlane = image.planes[0];
      final uPlane = image.planes[1];
      final vPlane = image.planes[2];

      final rawResults = await _channel.invokeMethod<List<dynamic>>(
        'detectYuv420',
        {
          'y': yPlane.bytes,
          'u': uPlane.bytes,
          'v': vPlane.bytes,
          'width': image.width,
          'height': image.height,
          'yRowStride': yPlane.bytesPerRow,
          'uvRowStride': uPlane.bytesPerRow,
          'uvPixelStride': uPlane.bytesPerPixel ?? 1,
          'rotationDegrees': rotationDegrees,
          'mirrorHorizontal': mirrorHorizontal,
          'confThreshold': confidenceThreshold,
          'iouThreshold': iouThreshold,
        },
      );

      return _mapNativeDetections(rawResults, currentDistanceMm);
    } on MissingPluginException {
      return [];
    } catch (e) {
      debugPrint('[YOLO] Camera inference error: $e');
      return [];
    }
  }

  /// Run real on-device YOLO detection on JPEG bytes (from ESP32-S3 OV2640 stream)
  Future<List<DetectionResult>> detectFromJpeg(
    Uint8List jpegBytes, {
    int rotationDegrees = 0,
    int? currentDistanceMm,
  }) async {
    if (!_isModelLoaded || jpegBytes.isEmpty) return [];

    try {
      final rawResults = await _channel.invokeMethod<List<dynamic>>(
        'detectJpeg',
        {
          'jpegBytes': jpegBytes,
          'rotationDegrees': rotationDegrees,
          'confThreshold': confidenceThreshold,
          'iouThreshold': iouThreshold,
        },
      );

      return _mapNativeDetections(rawResults, currentDistanceMm);
    } on MissingPluginException {
      return [];
    } catch (e) {
      debugPrint('[YOLO] JPEG inference error: $e');
      return [];
    }
  }

  /// Converts native ONNX detection maps into DetectionResult objects and
  /// associates LiDAR distance with the primary foreground obstacle.
  List<DetectionResult> _mapNativeDetections(
    List<dynamic>? rawResults,
    int? distanceMm,
  ) {
    if (rawResults == null || rawResults.isEmpty) {
      return const [];
    }

    final parsed = <DetectionResult>[];
    for (final item in rawResults) {
      if (item is! Map) continue;
      final int classId = (item['classId'] as num?)?.toInt() ?? 0;
      final double confidence =
          (item['confidence'] as num?)?.toDouble() ?? 0.0;
      final double left = (item['left'] as num?)?.toDouble() ?? 0.0;
      final double top = (item['top'] as num?)?.toDouble() ?? 0.0;
      final double width = (item['width'] as num?)?.toDouble() ?? 0.0;
      final double height = (item['height'] as num?)?.toDouble() ?? 0.0;

      final String label = (classId >= 0 && classId < _labels.length)
          ? _labels[classId]
          : 'object';

      parsed.add(
        DetectionResult(
          label: label,
          confidence: confidence,
          left: left.clamp(0.0, 1.0),
          top: top.clamp(0.0, 1.0),
          width: width.clamp(0.0, 1.0 - left.clamp(0.0, 1.0)),
          height: height.clamp(0.0, 1.0 - top.clamp(0.0, 1.0)),
          alertLevel: AlertLevel.unknown,
        ),
      );
    }

    if (parsed.isEmpty) return const [];

    final bool hasValidDistance =
        distanceMm != null && distanceMm > 0 && distanceMm <= 3500;
    if (!hasValidDistance) return parsed;

    // Associate LiDAR distance with the largest central obstacle (or largest overall)
    int primaryIdx = -1;
    double bestArea = -1.0;

    for (int i = 0; i < parsed.length; i++) {
      final det = parsed[i];
      if (!det.isCentralObstacle) continue;
      final area = det.width * det.height;
      if (area > bestArea) {
        bestArea = area;
        primaryIdx = i;
      }
    }

    if (primaryIdx == -1) {
      for (int i = 0; i < parsed.length; i++) {
        final area = parsed[i].width * parsed[i].height;
        if (area > bestArea) {
          bestArea = area;
          primaryIdx = i;
        }
      }
    }

    if (primaryIdx != -1) {
      parsed[primaryIdx] = parsed[primaryIdx].withDistance(distanceMm);
    }

    return parsed;
  }

  /// Fallback ONLY for headless Hardware Simulator mode when no physical camera
  /// is available on the test device. Never called during real Camera or ESP32-S3 use.
  List<DetectionResult> generateSimulatorFallbackDetections(int? distanceMm) {
    final bool hasDistance =
        distanceMm != null && distanceMm > 0 && distanceMm < 3500;
    final String primaryLabel =
        _activeModel == YoloModelType.yolov8n ? 'person [SIM]' : 'obstacle [SIM]';

    return [
      DetectionResult(
        label: primaryLabel,
        confidence: 0.90,
        left: 0.30,
        top: 0.22,
        width: 0.40,
        height: 0.52,
        distanceMm: hasDistance ? distanceMm : null,
        alertLevel: hasDistance
            ? AlertLevel.fromDistanceMm(distanceMm)
            : AlertLevel.unknown,
      ),
    ];
  }

  Future<void> dispose() async {
    try {
      await _channel.invokeMethod('dispose');
    } catch (_) {}
  }

  static const List<String> _defaultCocoLabels = [
    'person', 'bicycle', 'car', 'motorcycle', 'airplane', 'bus', 'train', 'truck', 'boat',
    'traffic light', 'fire hydrant', 'stop sign', 'bench', 'bird', 'cat', 'dog', 'horse',
    'sheep', 'cow', 'elephant', 'bear', 'zebra', 'giraffe', 'backpack', 'umbrella', 'handbag',
    'tie', 'suitcase', 'frisbee', 'skis', 'snowboard', 'sports ball', 'kite', 'baseball bat',
    'baseball glove', 'skateboard', 'surfboard', 'tennis racket', 'bottle', 'wine glass',
    'cup', 'fork', 'knife', 'spoon', 'bowl', 'banana', 'apple', 'sandwich', 'orange',
    'broccoli', 'carrot', 'hot dog', 'pizza', 'donut', 'cake', 'chair', 'couch',
    'potted plant', 'bed', 'dining table', 'toilet', 'tv', 'laptop', 'mouse', 'remote',
    'keyboard', 'cell phone', 'microwave', 'oven', 'toaster', 'sink', 'refrigerator',
    'book', 'clock', 'vase', 'scissors', 'teddy bear', 'hair drier', 'toothbrush'
  ];
}
