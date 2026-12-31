import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Manages phone microphone speech-to-text input and Android Text-to-Speech output.
class VoiceAssistantService {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechAvailable = false;
  bool _ttsInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  bool get isSpeechAvailable => _speechAvailable;

  /// Initialize speech recognition and TTS engines.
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
  Future<void> speak(
    String text, {
    required bool silentMode,
    double speechRate = 0.5,
  }) async {
    if (silentMode || text.trim().isEmpty) return;
    await initialize();
    _isSpeaking = true;
    try {
      await _tts.setSpeechRate(speechRate.clamp(0.1, 1.0));
      await _tts.speak(text);
    } finally {
      _isSpeaking = false;
    }
  }

  /// Immediately stop any active TTS speech.
  Future<void> stopSpeaking() async {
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
