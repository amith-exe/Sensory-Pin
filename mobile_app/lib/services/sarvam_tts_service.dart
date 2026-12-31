import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Result of testing a Sarvam AI TTS key / synthesis call.
class SarvamTestResult {
  final bool isValid;
  final String message;

  const SarvamTestResult({
    required this.isValid,
    required this.message,
  });
}

/// REST client for Sarvam AI Bulbul Text-to-Speech API (#26).
/// Returns raw WAV bytes or plays them via the native Android MediaPlayer bridge.
/// Callers always fall back cleanly to offline Android TTS on any failure.
class SarvamTtsService {
  static const String endpoint = 'https://api.sarvam.ai/text-to-speech';
  static const String defaultModel = 'bulbul:v2';
  static const String defaultLanguageCode = 'en-IN';
  static const String defaultSpeaker = 'anushka';
  static const MethodChannel _audioChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/assistive');

  final http.Client _client;
  final Future<bool> Function(Uint8List wavBytes)? _wavPlayer;
  final Future<void> Function()? _wavStopper;

  SarvamTtsService({
    http.Client? client,
    this._wavPlayer,
    this._wavStopper,
  }) : _client = client ?? http.Client();

  /// Request WAV synthesis bytes from Sarvam AI. Returns null on any error.
  Future<Uint8List?> synthesizeWav({
    required String apiKey,
    required String text,
    String languageCode = defaultLanguageCode,
    String speaker = defaultSpeaker,
    double speechRate = 0.50,
  }) async {
    final trimmedKey = apiKey.trim();
    final trimmedText = text.trim();
    if (trimmedKey.isEmpty || trimmedText.isEmpty) return null;

    // Map app speechRate (0.25..1.50, default 0.50) to Sarvam pace (0.5..2.0)
    final double pace = (speechRate * 2.0).clamp(0.5, 2.0);
    // Keep prompt concise for low latency
    final String safeText =
        trimmedText.length > 500 ? trimmedText.substring(0, 500) : trimmedText;

    try {
      final response = await _client
          .post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'application/json',
              'api-subscription-key': trimmedKey,
            },
            body: jsonEncode({
              'inputs': [safeText],
              'target_language_code': languageCode,
              'speaker': speaker,
              'model': defaultModel,
              'pace': pace,
              'enable_preprocessing': true,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('[SarvamTTS] HTTP ${response.statusCode}: ${response.body}');
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['audios'] is List) {
        final audios = decoded['audios'] as List;
        if (audios.isNotEmpty && audios.first is String) {
          final bytes = base64Decode(audios.first as String);
          if (bytes.isNotEmpty) {
            return Uint8List.fromList(bytes);
          }
        }
      }
      return null;
    } on SocketException {
      debugPrint('[SarvamTTS] No network; falling back to offline TTS.');
      return null;
    } on TimeoutException {
      debugPrint('[SarvamTTS] Request timed out; falling back to offline TTS.');
      return null;
    } catch (e) {
      debugPrint('[SarvamTTS] Error: $e');
      return null;
    }
  }

  /// Synthesize and play via native Android MediaPlayer.
  /// Returns `true` if Sarvam audio played; `false` triggers offline TTS fallback.
  Future<bool> speak({
    required String apiKey,
    required String text,
    required bool silentMode,
    String languageCode = defaultLanguageCode,
    String speaker = defaultSpeaker,
    double speechRate = 0.50,
  }) async {
    if (silentMode || apiKey.trim().isEmpty || text.trim().isEmpty) {
      return false;
    }

    final wavBytes = await synthesizeWav(
      apiKey: apiKey,
      text: text,
      languageCode: languageCode,
      speaker: speaker,
      speechRate: speechRate,
    );
    if (wavBytes == null || wavBytes.isEmpty) return false;

    if (_wavPlayer != null) {
      return await _wavPlayer(wavBytes);
    }

    try {
      final played = await _audioChannel.invokeMethod<bool>(
        'playWavBytes',
        {'bytes': wavBytes},
      );
      return played ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[SarvamTTS] Playback error: $e');
      return false;
    }
  }

  /// Validate a Sarvam AI API key using a short test phrase.
  Future<SarvamTestResult> validateAndTest({
    required String apiKey,
    String languageCode = defaultLanguageCode,
    String speaker = defaultSpeaker,
  }) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      return const SarvamTestResult(
        isValid: false,
        message: 'Enter a Sarvam AI API key first.',
      );
    }

    final wavBytes = await synthesizeWav(
      apiKey: trimmed,
      text: 'Sensory Pin voice ready.',
      languageCode: languageCode,
      speaker: speaker,
    );
    if (wavBytes == null || wavBytes.isEmpty) {
      return const SarvamTestResult(
        isValid: false,
        message:
            'Could not synthesize audio. Check your Sarvam API key and network.',
      );
    }

    if (_wavPlayer != null) {
      await _wavPlayer(wavBytes);
    } else {
      try {
        await _audioChannel.invokeMethod<bool>(
          'playWavBytes',
          {'bytes': wavBytes},
        );
      } on MissingPluginException {
        // Ignore in headless tests
      } catch (_) {}
    }

    return const SarvamTestResult(
      isValid: true,
      message: 'Sarvam AI voice connected successfully.',
    );
  }

  Future<void> stop() async {
    if (_wavStopper != null) {
      await _wavStopper();
      return;
    }
    try {
      await _audioChannel.invokeMethod<void>('stopWavPlayback');
    } on MissingPluginException {
      // Expected in unit/widget tests
    } catch (_) {}
  }

  void dispose() {
    _client.close();
  }
}
