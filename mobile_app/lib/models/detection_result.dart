import 'package:flutter/material.dart';
import '../ui/theme/app_theme.dart';
import 'app_config.dart';

/// Represents a detected object bounding box with associated label,
/// confidence score, and optional attached LiDAR distance measurement.
class DetectionResult {
  final String label;
  final double confidence;
  
  // Normalized bounding box coordinates [0.0 - 1.0]
  final double left;
  final double top;
  final double width;
  final double height;

  final int? distanceMm;
  final AlertLevel alertLevel;

  const DetectionResult({
    required this.label,
    required this.confidence,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.distanceMm,
    this.alertLevel = AlertLevel.unknown,
  });

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + (width / 2.0);
  double get centerY => top + (height / 2.0);

  double? get distanceCm => distanceMm != null && distanceMm! > 0 ? distanceMm! / 10.0 : null;

  /// Returns whether this detection is in the central navigation path of the user
  bool get isCentralObstacle {
    return centerX >= 0.25 && centerX <= 0.75;
  }

  Color get boxColor {
    switch (alertLevel) {
      case AlertLevel.danger:
        return AppTheme.alertDanger;
      case AlertLevel.caution:
        return AppTheme.alertCaution;
      case AlertLevel.safe:
        return AppTheme.alertSafe;
      case AlertLevel.unknown:
        return AppTheme.primary;
    }
  }

  DetectionResult withDistance(int? newDistanceMm) {
    return DetectionResult(
      label: label,
      confidence: confidence,
      left: left,
      top: top,
      width: width,
      height: height,
      distanceMm: newDistanceMm,
      alertLevel: newDistanceMm != null 
          ? AlertLevel.fromDistanceMm(newDistanceMm) 
          : AlertLevel.unknown,
    );
  }
}

