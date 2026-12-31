import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../services/gemini_vision_service.dart';
import '../services/profile_settings_service.dart';
import '../services/sarvam_tts_service.dart';
import '../services/voice_assistant_service.dart';
import 'perception_controller.dart';

enum AssistantSessionState {
  idle,
  listening,
  capturing,
  analyzing,
  speaking,
  timedOut,
  error,
}

/// Manages the Gemini Visual Assistant session, voice Q&A, scene capture,
/// Navigation vs. Deaf-Blind output, and inactivity auto-timeout.
class GeminiAssistantController extends ChangeNotifier {
  final PerceptionController perception;
  final ProfileSettingsService settings;
  final GeminiVisionService _gemini;
  final VoiceAssistantService _voice;

  AssistantSessionState _state = AssistantSessionState.idle;
  AssistantSessionState get state => _state;

  String _lastQuestion = '';
  String get lastQuestion => _lastQuestion;

  String _responseText = '';
  String get responseText => _responseText;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Uint8List? _lastSnapshotJpeg;
  Uint8List? get lastSnapshotJpeg => _lastSnapshotJpeg;

  int _remainingSeconds = 0;
  int get remainingSeconds => _remainingSeconds;

  Timer? _inactivityTimer;
  bool _disposed = false;

  GeminiAssistantController({
    required this.perception,
    required this.settings,
    GeminiVisionService? gemini,
    VoiceAssistantService? voice,
  })  : _gemini = gemini ?? GeminiVisionService(),
        _voice = voice ?? VoiceAssistantService(sarvam: SarvamTtsService());

  bool get isBusy =>
      _state == AssistantSessionState.capturing ||
      _state == AssistantSessionState.analyzing;

  /// Trigger a manual room description ("Describe what is in front of me.").
  Future<void> describeRoom() async {
    await askQuestion('Describe what is in front of me.');
  }

  /// Start listening on the phone microphone for a user question.
  Future<void> startVoiceQuestion() async {
    if (isBusy) return;

    _cancelInactivityTimer();
    _errorMessage = null;
    _lastQuestion = '';
    _setState(AssistantSessionState.listening);

    bool submitted = false;
    final started = await _voice.startListening(
      onResult: (words, isFinal) {
        if (_disposed) return;
        _lastQuestion = words;
        notifyListeners();
        if (isFinal && !submitted) {
          submitted = true;
          final q = words.trim().isNotEmpty
              ? words.trim()
              : 'Describe what is in front of me.';
          askQuestion(q);
        }
      },
      onError: (err) {
        if (_disposed) return;
        _errorMessage = err;
        _setState(AssistantSessionState.error);
      },
    );

    if (!started && _state == AssistantSessionState.listening) {
      _setState(AssistantSessionState.error);
    }
  }

  /// Capture the latest active camera frame and send [question] to Gemini 2.5 Flash.
  Future<void> askQuestion(String question) async {
    if (isBusy) return;

    _cancelInactivityTimer();
    await _voice.stopListening();
    await _voice.stopSpeaking();

    _errorMessage = null;
    _lastQuestion = question.trim();

    final activeKey = settings.hasApiKey
        ? settings.apiKey
        : perception.profile.geminiApiKey.trim();
    if (activeKey.isEmpty) {
      _errorMessage =
          'Gemini API key is not set. Open Developer Mode → API Keys & Services to add your key.';
      _setState(AssistantSessionState.error);
      return;
    }

    _setState(AssistantSessionState.capturing);
    final jpegBytes = await perception.captureLatestJpeg();
    if (_disposed) return;

    if (jpegBytes == null || jpegBytes.isEmpty) {
      _errorMessage =
          'No camera frame available. Ensure Phone Camera or ESP32-S3 stream is active.';
      _setState(AssistantSessionState.error);
      return;
    }

    _lastSnapshotJpeg = jpegBytes;
    _setState(AssistantSessionState.analyzing);

    try {
      final int distanceMm = perception.latestDistanceMm;
      final answer = await _gemini.analyzeImage(
        apiKey: activeKey,
        jpegBytes: jpegBytes,
        question: _lastQuestion,
        distanceMm: distanceMm > 0 ? distanceMm : null,
      );
      if (_disposed) return;

      _responseText = answer;

      final bool silent =
          settings.isDeafBlindMode || perception.isDeafBlindMode;
      if (silent) {
        // Deaf-Blind Mode: completely silent, haptic confirmation + visual text
        HapticFeedback.mediumImpact();
        _setState(AssistantSessionState.idle);
        _startInactivityTimer();
      } else {
        // Navigation Mode: prefer Sarvam AI TTS with automatic offline fallback
        _setState(AssistantSessionState.speaking);
        await _voice.speak(
          answer,
          silentMode: false,
          speechRate: perception.profile.ttsSpeechRate,
          sarvamApiKey: settings.sarvamApiKey,
          sarvamLanguageCode: settings.sarvamLanguageCode,
          sarvamSpeaker: settings.sarvamSpeaker,
        );
        if (_disposed) return;
        if (_state == AssistantSessionState.speaking) {
          _setState(AssistantSessionState.idle);
          _startInactivityTimer();
        }
      }
    } on GeminiServiceException catch (e) {
      if (_disposed) return;
      _errorMessage = e.userMessage;
      _setState(AssistantSessionState.error);
      final bool silent =
          settings.isDeafBlindMode || perception.isDeafBlindMode;
      if (!silent) {
        await _voice.speak(
          e.userMessage,
          silentMode: false,
          speechRate: perception.profile.ttsSpeechRate,
        );
      }
    }
  }

  /// Manually stop listening, speaking, and any active inactivity countdown.
  Future<void> stopAssistant() async {
    _cancelInactivityTimer();
    await _voice.stopListening();
    await _voice.stopSpeaking();
    _setState(AssistantSessionState.idle);
  }

  void _startInactivityTimer() {
    _cancelInactivityTimer();
    final timeout = settings.inactivityTimeoutSeconds;
    if (timeout <= 0) return;

    _remainingSeconds = timeout;
    notifyListeners();

    _inactivityTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        _onInactivityTimeout();
      } else {
        _remainingSeconds--;
        notifyListeners();
      }
    });
  }

  Future<void> _onInactivityTimeout() async {
    _remainingSeconds = 0;
    await _voice.stopListening();
    await _voice.stopSpeaking();
    HapticFeedback.lightImpact();
    _setState(AssistantSessionState.timedOut);
    final bool silent =
        settings.isDeafBlindMode || perception.isDeafBlindMode;
    if (!silent) {
      await _voice.speak('Voice assistant timed out.', silentMode: false);
    }
  }

  void _cancelInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
    _remainingSeconds = 0;
  }

  void _setState(AssistantSessionState next) {
    _state = next;
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelInactivityTimer();
    _voice.dispose();
    _gemini.dispose();
    super.dispose();
  }
}
