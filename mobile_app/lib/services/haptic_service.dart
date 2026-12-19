import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';

/// Service providing assistive haptic vibration feedback
/// for real-time LiDAR proximity warnings and silent directional navigation cues.
class HapticService {
  static const MethodChannel _channel =
      MethodChannel('com.sensorypin.sensory_pin_app/haptics');

  bool enabled = true;
  DateTime _lastHapticTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastDangerTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastNavCueTime = DateTime.fromMillisecondsSinceEpoch(0);

  String _lastArbitrationNote = 'Ready';
  String get lastArbitrationNote => _lastArbitrationNote;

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
        _lastDangerTime = now;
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

  /// Trigger distinct directional vibration pattern for walking navigation cues.
  /// Defers when a critical LiDAR danger (<50cm) fired recently unless [force] is set.
  Future<bool> triggerNavCue(
    NavDirection direction, {
    bool force = false,
  }) async {
    if (!enabled || direction == NavDirection.none) {
      _lastArbitrationNote = enabled ? 'No cue' : 'Haptics muted';
      return false;
    }

    final now = DateTime.now();
    if (!force && now.difference(_lastDangerTime).inMilliseconds < 600) {
      _lastArbitrationNote =
          'Deferred ${direction.code}: LiDAR <50cm danger priority';
      return false;
    }

    if (!force && now.difference(_lastNavCueTime).inMilliseconds < 350) {
      _lastArbitrationNote = 'Debounced ${direction.code}';
      return false;
    }

    _lastNavCueTime = now;
    _lastArbitrationNote =
        'Fired ${direction.code} (${direction.tactilePatternDesc})';

    try {
      final triggered = await _channel.invokeMethod<bool>('triggerCue', {
        'direction': direction.code,
      });
      if (triggered == true) {
        return true;
      }
    } on MissingPluginException {
      // Expected in unit tests / desktop targets; fall back to Flutter HapticFeedback
    } catch (e) {
      debugPrint('[HAPTICS] Native directional trigger error: $e');
    }

    await _fallbackTrigger(direction);
    return true;
  }

  Future<void> _fallbackTrigger(NavDirection direction) async {
    switch (direction) {
      case NavDirection.left:
        await HapticFeedback.lightImpact();
        await Future<void>.delayed(const Duration(milliseconds: 90));
        await HapticFeedback.lightImpact();
        break;
      case NavDirection.right:
        await HapticFeedback.heavyImpact();
        break;
      case NavDirection.straight:
        await HapticFeedback.selectionClick();
        break;
      case NavDirection.arrived:
        await HapticFeedback.mediumImpact();
        await Future<void>.delayed(const Duration(milliseconds: 90));
        await HapticFeedback.heavyImpact();
        break;
      case NavDirection.none:
        break;
    }
  }
}
