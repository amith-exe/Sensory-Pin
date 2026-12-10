import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service managing the device's internal camera for standalone testing
/// and real-time YOLO object detection without ESP32-S3 hardware.
class PhoneCameraService {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _selectedCameraIndex = 0;
  bool _isInitialized = false;
  bool _isStreaming = false;
  void Function(CameraImage image)? _activeStreamCallback;

  CameraController? get controller => _controller;
  bool get isInitialized =>
      _isInitialized && _controller != null && _controller!.value.isInitialized;
  bool get isStreaming => _isStreaming;
  int get cameraCount => _cameras.length;

  int get sensorOrientation =>
      _cameras.isNotEmpty ? _cameras[_selectedCameraIndex].sensorOrientation : 90;

  bool get isFrontCamera =>
      _cameras.isNotEmpty &&
      _cameras[_selectedCameraIndex].lensDirection == CameraLensDirection.front;

  /// Computes clockwise rotation degrees needed to make raw sensor YUV420 buffers
  /// match the current upright CameraPreview orientation.
  int getInferenceRotationDegrees() {
    if (!isInitialized) return 90;

    final DeviceOrientation orientation = _controller!.value.deviceOrientation;
    int deviceAngle = 0;
    switch (orientation) {
      case DeviceOrientation.portraitUp:
        deviceAngle = 0;
        break;
      case DeviceOrientation.landscapeLeft:
        deviceAngle = 90;
        break;
      case DeviceOrientation.portraitDown:
        deviceAngle = 180;
        break;
      case DeviceOrientation.landscapeRight:
        deviceAngle = 270;
        break;
    }

    if (isFrontCamera) {
      return (sensorOrientation + deviceAngle) % 360;
    } else {
      return (sensorOrientation - deviceAngle + 360) % 360;
    }
  }

  /// Initialize available cameras and select back camera by default
  Future<bool> initialize() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        debugPrint('[Camera] No device cameras found');
        return false;
      }

      // Default to back camera
      _selectedCameraIndex = _cameras.indexWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back,
      );
      if (_selectedCameraIndex == -1) _selectedCameraIndex = 0;

      return await _initCurrentCamera();
    } catch (e) {
      debugPrint('[Camera] Error initializing cameras: $e');
      return false;
    }
  }

  Future<bool> _initCurrentCamera() async {
    if (_cameras.isEmpty) return false;

    await stopImageStream();
    await _controller?.dispose();
    _isInitialized = false;

    _controller = CameraController(
      _cameras[_selectedCameraIndex],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await _controller!.initialize();
      _isInitialized = true;
      return true;
    } catch (e) {
      debugPrint('[Camera] Failed to initialize camera controller: $e');
      return false;
    }
  }

  /// Start streaming live YUV420 camera frames for real-time YOLO inference
  Future<void> startImageStream(void Function(CameraImage image) onFrame) async {
    if (!isInitialized) return;
    _activeStreamCallback = onFrame;
    if (_isStreaming) return;

    try {
      await _controller!.startImageStream((CameraImage image) {
        _activeStreamCallback?.call(image);
      });
      _isStreaming = true;
    } catch (e) {
      debugPrint('[Camera] Failed to start image stream: $e');
      _isStreaming = false;
    }
  }

  /// Stop live image streaming
  Future<void> stopImageStream() async {
    _activeStreamCallback = null;
    if (!_isStreaming || _controller == null) {
      _isStreaming = false;
      return;
    }

    try {
      if (_controller!.value.isStreamingImages) {
        await _controller!.stopImageStream();
      }
    } catch (e) {
      debugPrint('[Camera] Error stopping image stream: $e');
    } finally {
      _isStreaming = false;
    }
  }

  /// Flip between available cameras (front / back)
  Future<bool> switchCamera() async {
    if (_cameras.length < 2) return false;
    final prevCallback = _activeStreamCallback;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    final ok = await _initCurrentCamera();
    if (ok && prevCallback != null) {
      await startImageStream(prevCallback);
    }
    return ok;
  }

  Future<void> dispose() async {
    await stopImageStream();
    _isInitialized = false;
    await _controller?.dispose();
    _controller = null;
  }
}
