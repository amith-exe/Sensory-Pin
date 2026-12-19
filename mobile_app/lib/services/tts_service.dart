import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native Android TextToSpeech bridge via `com.sensorypin.sensory_pin_app/assistive`.
/// Only invoked when Navigation Mode + TTS are enabled (never in Deaf-Blind Mode).
class TtsService {
  static const MethodChannel _channel =
      MethodChannel('com.sensorypin.sensory_pin_app/assistive');

  Future<void> speak(String text, {double speechRate = 0.50}) async {
    if (text.trim().isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('speak', {
        'text': text,
        'speechRate': speechRate,
      });
    } on MissingPluginException {
      // Expected in unit/widget tests
    } catch (e) {
      debugPrint('[TtsService] speak error: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stopSpeaking');
    } on MissingPluginException {
      // Expected in unit/widget tests
    } catch (e) {
      debugPrint('[TtsService] stop error: $e');
    }
  }
}
