import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'sarvam_tts_service.dart';

/// Manages phone microphone speech-to-text input and voice output.
/// Prefers Sarvam AI TTS (#26) when configured, falling back automatically
/// to offline Android Text-to-Speech. Strictly silent in Deaf-Blind mode.
class VoiceAssistantService {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final SarvamTtsService? _sarvam;

  bool _speechAvailable = false;
  bool _ttsInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  VoiceAssistantService({this._sarvam});

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  bool get isSpeechAvailable => _speechAvailable;

  /// Initialize speech recognition and offline TTS engines.
  Future<bool> initialize() async {
    if (!_ttsInitialized) {
      try {
        await _tts.setLanguage('en-US');
        await _tts.setSpeechRate(0.5);
        await _tts.setPitch(1.0);
        await _tts.awaitSpeakCompletion(true);
        _tts.setStartHandler(() => _isSpeaking = true);
        _tts.setCompletionHandler(() => _isSpeaking = false);
        _tts.setCancelHandler(() => _isSpeaking = false);
        _tts.setErrorHandler((_) => _isSpeaking = false);
        _ttsInitialized = true;
      } catch (e) {
        debugPrint('[Voice] TTS init error: $e');
      }
    }

    if (!_speechAvailable) {
      try {
        _speechAvailable = await _speech.initialize(
          onError: (err) {
            debugPrint('[Voice] STT error: ${err.errorMsg}');
            _isListening = false;
          },
          onStatus: (status) {
            if (status == 'done' || status == 'notListening') {
              _isListening = false;
            }
          },
        );
      } catch (e) {
        debugPrint('[Voice] STT init error: $e');
        _speechAvailable = false;
      }
    }

    return _speechAvailable;
  }

  /// Start listening to the phone microphone for a user question.
  Future<bool> startListening({
    required void Function(String words, bool isFinal) onResult,
    required void Function(String error) onError,
  }) async {
    await stopSpeaking();

    final available = await initialize();
    if (!available) {
      onError(
        'Microphone or speech recognition is unavailable. Check microphone permission.',
      );
      return false;
    }

    if (_isListening) {
      await stopListening();
    }

    _isListening = true;
    await _speech.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: SpeechListenOptions(
        cancelOnError: true,
        partialResults: true,
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 3),
      ),
    );
    return true;
  }

  /// Stop microphone listening.
  Future<void> stopListening() async {
    if (_isListening || _speech.isListening) {
      await _speech.stop();
    }
    _isListening = false;
  }

  /// Speak response aloud unless Deaf-Blind (silent) mode is active.
  /// Tries Sarvam AI first if [sarvamApiKey] is supplied, otherwise falls back
  /// seamlessly to offline FlutterTts.
  Future<void> speak(
    String text, {
    required bool silentMode,
    double speechRate = 0.5,
    String sarvamApiKey = '',
    String sarvamLanguageCode = SarvamTtsService.defaultLanguageCode,
    String sarvamSpeaker = SarvamTtsService.defaultSpeaker,
  }) async {
    if (silentMode || text.trim().isEmpty) return;

    if (_sarvam != null && sarvamApiKey.trim().isNotEmpty) {
      _isSpeaking = true;
      try {
        final played = await _sarvam.speak(
          apiKey: sarvamApiKey,
          text: text,
          silentMode: false,
          languageCode: sarvamLanguageCode,
          speaker: sarvamSpeaker,
          speechRate: speechRate,
        );
        if (played) {
          _isSpeaking = false;
          return;
        }
      } catch (e) {
        debugPrint('[Voice] Sarvam TTS failed, falling back to offline: $e');
      } finally {
        _isSpeaking = false;
      }
    }

    await initialize();
    _isSpeaking = true;
    try {
      await _tts.setSpeechRate(speechRate.clamp(0.1, 1.0));
      await _tts.speak(text);
    } finally {
      _isSpeaking = false;
    }
  }

  /// Immediately stop any active TTS speech (Sarvam or offline).
  Future<void> stopSpeaking() async {
    await _sarvam?.stop();
    if (_isSpeaking) {
      await _tts.stop();
      _isSpeaking = false;
    }
  }

  Future<void> dispose() async {
    await stopListening();
    await stopSpeaking();
  }
}
