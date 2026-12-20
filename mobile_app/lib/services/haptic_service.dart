import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';

/// Unified haptic vibration engine handling:
/// - Real-time LiDAR proximity alerts (Danger priority < 600ms arbitration)
/// - Distinct directional navigation waveforms via [DirectionalHapticEngine]
/// - Incoming call ring cadence, Gemini ticks, and SOS bursts
class HapticService {
  static const MethodChannel _directionalChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/haptics');
  static const MethodChannel _assistiveChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/assistive');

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
        _vibrateWaveform([0, 100, 100, 100]);
        HapticFeedback.heavyImpact();
        _lastHapticTime = now;
        _lastDangerTime = now;
        break;

      case AlertLevel.caution:
        _vibrateWaveform([0, 120]);
        HapticFeedback.mediumImpact();
        _lastHapticTime = now;
        break;

      case AlertLevel.safe:
      case AlertLevel.unknown:
        break;
    }
  }

  /// Trigger distinct directional vibration pattern for walking navigation cues.
  /// Defers when a critical LiDAR danger fired recently unless [force] is set.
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

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final triggered = await _directionalChannel.invokeMethod<bool>(
          'triggerCue',
          {'direction': direction.code},
        );
        if (triggered == true) {
          return true;
        }
      } on MissingPluginException {
        // Expected in unit tests / desktop targets; fall back to Flutter HapticFeedback
      } catch (e) {
        debugPrint('[HAPTICS] Native directional trigger error: $e');
      }
    }

    unawaited(_fallbackTrigger(direction));
    return true;
  }

  /// Compatibility helper for manual directional testing & assistive cues.
  Future<void> triggerNavPattern(NavDirection direction) async {
    await triggerNavCue(direction, force: true);
  }

  /// Rhythmic ring cadence for incoming phone call override (#3)
  void triggerCallRing() {
    if (!enabled) return;
    _vibrateWaveform([0, 220, 120, 220, 400, 220, 120, 220]);
    unawaited(HapticFeedback.vibrate());
  }

  /// Short tick when Gemini starts thinking or finishes ready (#6)
  void triggerGeminiTick({bool ready = false}) {
    if (!enabled) return;
    if (ready) {
      _vibrateWaveform([0, 60, 80, 60]);
    } else {
      _vibrateWaveform([0, 60]);
    }
    unawaited(HapticFeedback.selectionClick());
  }

  /// Urgent SOS vibration pattern
  void triggerSos() {
    if (!enabled) return;
    _vibrateWaveform([0, 300, 100, 300, 100, 300]);
    unawaited(HapticFeedback.heavyImpact());
  }

  Future<void> _vibrateWaveform(List<int> timingsMs) async {
    try {
      await _assistiveChannel.invokeMethod<void>('vibrateWaveform', {
        'timings': timingsMs,
      });
    } on MissingPluginException {
      // Expected in unit/widget tests
    } catch (_) {}
  }

  Future<void> _fallbackTrigger(NavDirection direction) async {
    switch (direction) {
      case NavDirection.left:
        await HapticFeedback.lightImpact();
        if (!kIsWeb && Platform.isAndroid) {
          await Future<void>.delayed(const Duration(milliseconds: 90));
          await HapticFeedback.lightImpact();
        }
        break;
      case NavDirection.right:
        await HapticFeedback.heavyImpact();
        break;
      case NavDirection.straight:
        await HapticFeedback.selectionClick();
        break;
      case NavDirection.uTurn:
        await HapticFeedback.mediumImpact();
        if (!kIsWeb && Platform.isAndroid) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          await HapticFeedback.mediumImpact();
        }
        break;
      case NavDirection.arrived:
        await HapticFeedback.mediumImpact();
        if (!kIsWeb && Platform.isAndroid) {
          await Future<void>.delayed(const Duration(milliseconds: 90));
          await HapticFeedback.heavyImpact();
        }
        break;
      case NavDirection.none:
        break;
    }
  }
}
