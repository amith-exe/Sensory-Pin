import 'package:flutter/services.dart';
import '../models/app_config.dart';

/// Service providing assistive haptic vibration feedback
/// for proximity warnings, map turns, calls, Gemini ticks, and SOS alerts.
class HapticService {
  static const MethodChannel _channel =
      MethodChannel('com.sensorypin.sensory_pin_app/assistive');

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
        // Critical proximity: Rapid double pulse
        _vibrateWaveform([0, 100, 100, 100]);
        HapticFeedback.heavyImpact();
        _lastHapticTime = now;
        break;

      case AlertLevel.caution:
        // Moderate proximity: Single medium pulse
        _vibrateWaveform([0, 120]);
        HapticFeedback.mediumImpact();
        _lastHapticTime = now;
        break;

      case AlertLevel.safe:
      case AlertLevel.unknown:
        // No haptic actuation
        break;
    }
  }

  /// Distinct vibration signature for directional Google Maps turns (#4)
  void triggerNavPattern(NavDirection direction) {
    if (!enabled) return;
    switch (direction) {
      case NavDirection.left:
        _vibrateWaveform([0, 180, 120, 180]);
        HapticFeedback.mediumImpact();
        break;
      case NavDirection.right:
        _vibrateWaveform([0, 180, 120, 180]);
        HapticFeedback.mediumImpact();
        break;
      case NavDirection.straight:
        _vibrateWaveform([0, 110]);
        HapticFeedback.lightImpact();
        break;
      case NavDirection.uTurn:
        _vibrateWaveform([0, 120, 80, 120, 80, 120]);
        HapticFeedback.heavyImpact();
        break;
      case NavDirection.arrived:
        _vibrateWaveform([0, 140, 90, 140, 90, 220]);
        HapticFeedback.mediumImpact();
        break;
    }
  }

  /// Rhythmic ring cadence for incoming phone call override (#3)
  void triggerCallRing() {
    if (!enabled) return;
    _vibrateWaveform([0, 220, 120, 220, 400, 220, 120, 220]);
    HapticFeedback.vibrate();
  }

  /// Short tick when Gemini starts thinking or finishes ready (#6)
  void triggerGeminiTick({bool ready = false}) {
    if (!enabled) return;
    if (ready) {
      _vibrateWaveform([0, 60, 80, 60]);
    } else {
      _vibrateWaveform([0, 60]);
    }
    HapticFeedback.selectionClick();
  }

  /// Urgent SOS vibration pattern
  void triggerSos() {
    if (!enabled) return;
    _vibrateWaveform([0, 300, 100, 300, 100, 300]);
    HapticFeedback.heavyImpact();
  }

  Future<void> _vibrateWaveform(List<int> timingsMs) async {
    try {
      await _channel.invokeMethod<void>('vibrateWaveform', {
        'timings': timingsMs,
      });
    } on MissingPluginException {
      // Expected in unit/widget tests
    } catch (_) {}
  }
}

