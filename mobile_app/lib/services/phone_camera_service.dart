import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

/// Service managing the device's internal camera for standalone testing
/// and calibration of YOLO object detection models without ESP32-S3 hardware.
class PhoneCameraService {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _selectedCameraIndex = 0;
  bool _isInitialized = false;

  CameraController? get controller => _controller;
  bool get isInitialized => _isInitialized && _controller != null && _controller!.value.isInitialized;
  int get cameraCount => _cameras.length;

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

    await _controller?.dispose();
    _isInitialized = false;

    _controller = CameraController(
      _cameras[_selectedCameraIndex],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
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

  /// Flip between available cameras (front / back)
  Future<bool> switchCamera() async {
    if (_cameras.length < 2) return false;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    return await _initCurrentCamera();
  }

  /// Take a snapshot for YOLO processing
  Future<XFile?> takePicture() async {
    if (!isInitialized) return null;
    try {
      return await _controller!.takePicture();
    } catch (e) {
      debugPrint('[Camera] Error capturing picture: $e');
      return null;
    }
  }

  Future<void> dispose() async {
    _isInitialized = false;
    await _controller?.dispose();
    _controller = null;
  }
}

