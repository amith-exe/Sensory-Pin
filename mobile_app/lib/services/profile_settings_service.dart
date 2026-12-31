import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'credentials_service.dart';

/// Output mode for the Gemini Visual Assistant.
enum AssistantFeedbackMode {
  navigation(
    title: 'Navigation Mode',
    subtitle: 'Speaks responses aloud via Sarvam AI / Android TTS',
  ),
  deafBlind(
    title: 'Deaf-Blind Mode',
    subtitle: 'Completely silent; displays text on screen with haptic cue',
  );

  final String title;
  final String subtitle;

  const AssistantFeedbackMode({
    required this.title,
    required this.subtitle,
  });
}

/// Manages local persistence for feedback mode and inactivity timeout.
/// Secret API keys are delegated exclusively to [CredentialsService] (#27).
class ProfileSettingsService extends ChangeNotifier {
  static const String _modePrefKey = 'sensory_pin_assistant_mode';
  static const String _timeoutPrefKey = 'sensory_pin_assistant_timeout_sec';
  static const int defaultTimeoutSeconds = 30;

  CredentialsService? _credentials;
  AssistantFeedbackMode _feedbackMode = AssistantFeedbackMode.navigation;
  int _inactivityTimeoutSeconds = defaultTimeoutSeconds;
  bool _isLoaded = false;

  ProfileSettingsService({this._credentials});

  /// Attach the centralized [CredentialsService] instance.
  void attachCredentials(CredentialsService credentials) {
    if (identical(_credentials, credentials)) return;
    _credentials?.removeListener(_onCredentialsChanged);
    _credentials = credentials;
    _credentials?.addListener(_onCredentialsChanged);
    notifyListeners();
  }

  void _onCredentialsChanged() => notifyListeners();

  String get apiKey => _credentials?.geminiApiKey ?? '';
  bool get hasApiKey => _credentials?.hasGeminiKey ?? false;
  String get sarvamApiKey => _credentials?.sarvamApiKey ?? '';
  bool get hasSarvamKey => _credentials?.hasSarvamKey ?? false;
  String get sarvamLanguageCode =>
      _credentials?.sarvamLanguageCode ?? CredentialsService.defaultSarvamLanguage;
  String get sarvamSpeaker =>
      _credentials?.sarvamSpeaker ?? CredentialsService.defaultSarvamSpeaker;

  AssistantFeedbackMode get feedbackMode => _feedbackMode;
  bool get isDeafBlindMode => _feedbackMode == AssistantFeedbackMode.deafBlind;
  int get inactivityTimeoutSeconds => _inactivityTimeoutSeconds;
  bool get isLoaded => _isLoaded;

  /// Load saved non-secret assistant preferences.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeName = prefs.getString(_modePrefKey);
      _feedbackMode = AssistantFeedbackMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => AssistantFeedbackMode.navigation,
      );
      _inactivityTimeoutSeconds =
          prefs.getInt(_timeoutPrefKey) ?? defaultTimeoutSeconds;
    } catch (e) {
      debugPrint('[ProfileSettings] Error loading settings: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  /// Update Navigation vs. Deaf-Blind mode.
  Future<void> setFeedbackMode(AssistantFeedbackMode mode) async {
    if (_feedbackMode == mode) return;
    _feedbackMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modePrefKey, mode.name);
    notifyListeners();
  }

  /// Update inactivity timeout in seconds (0 disables auto-timeout).
  Future<void> setInactivityTimeoutSeconds(int seconds) async {
    _inactivityTimeoutSeconds = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_timeoutPrefKey, seconds);
    notifyListeners();
  }

  @override
  void dispose() {
    _credentials?.removeListener(_onCredentialsChanged);
    super.dispose();
  }
}
