import 'package:flutter/services.dart';
import '../models/app_config.dart';

/// Service providing assistive haptic vibration feedback
/// based on real-time LiDAR proximity warnings.
class HapticService {
  bool enabled = true;
  DateTime _lastHapticTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Trigger haptic alerts corresponding to proximity level
  void triggerAlert(AlertLevel level) {
    if (!enabled) return;

    final now = DateTime.now();
    if (now.difference(_lastHapticTime).inMilliseconds < 400) {
      return; // Debounce
    }

    switch (level) {
      case AlertLevel.danger:
        // Critical proximity (<50cm): Strong, urgent feedback
        HapticFeedback.heavyImpact();
        HapticFeedback.vibrate();
        _lastHapticTime = now;
        break;

      case AlertLevel.caution:
        // Moderate proximity (50-100cm): Medium pulse
        HapticFeedback.mediumImpact();
        _lastHapticTime = now;
        break;

      case AlertLevel.safe:
      case AlertLevel.unknown:
        // No haptic actuation
        break;
    }
  }
}

