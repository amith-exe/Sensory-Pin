import 'dart:typed_data';
import 'app_config.dart';

/// Represents a synchronized perception frame containing image data
/// and physical LiDAR distance reading.
class StreamFrame {
  final Uint8List imageBytes;
  final int distanceMm;
  final DateTime timestamp;
  final int? frameLength;

  StreamFrame({
    required this.imageBytes,
    required this.distanceMm,
    DateTime? timestamp,
    this.frameLength,
  }) : timestamp = timestamp ?? DateTime.now();

  double get distanceCm => distanceMm > 0 ? distanceMm / 10.0 : 0.0;
  double get distanceMeters => distanceMm > 0 ? distanceMm / 1000.0 : 0.0;

  AlertLevel get alertLevel => AlertLevel.fromDistanceMm(distanceMm);

  bool get hasValidDistance => distanceMm > 0 && distanceMm < 3500;
}

