import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Output mode for the Gemini Visual Assistant.
enum AssistantFeedbackMode {
  navigation(
    title: 'Navigation Mode',
    subtitle: 'Speaks responses aloud via Android Text-to-Speech',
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

/// Manages local persistence for the Gemini API key (encrypted via Keystore),
/// feedback mode (Navigation vs. Deaf-Blind), and inactivity timeout.
class ProfileSettingsService extends ChangeNotifier {
  static const String _apiKeyStorageKey = 'sensory_pin_gemini_api_key';
  static const String _modePrefKey = 'sensory_pin_assistant_mode';
  static const String _timeoutPrefKey = 'sensory_pin_assistant_timeout_sec';
  static const int defaultTimeoutSeconds = 30;

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  String _apiKey = '';
  AssistantFeedbackMode _feedbackMode = AssistantFeedbackMode.navigation;
  int _inactivityTimeoutSeconds = defaultTimeoutSeconds;
  bool _isLoaded = false;

  String get apiKey => _apiKey;
  bool get hasApiKey => _apiKey.trim().isNotEmpty;
  AssistantFeedbackMode get feedbackMode => _feedbackMode;
  bool get isDeafBlindMode => _feedbackMode == AssistantFeedbackMode.deafBlind;
  int get inactivityTimeoutSeconds => _inactivityTimeoutSeconds;
  bool get isLoaded => _isLoaded;

  /// Load saved settings from secure storage and shared preferences.
  Future<void> load() async {
    try {
      final storedKey = await _secureStorage.read(key: _apiKeyStorageKey);
      _apiKey = storedKey?.trim() ?? '';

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

  /// Persist Gemini API key securely on device.
  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    _apiKey = trimmed;
    if (trimmed.isEmpty) {
      await _secureStorage.delete(key: _apiKeyStorageKey);
    } else {
      await _secureStorage.write(key: _apiKeyStorageKey, value: trimmed);
    }
    notifyListeners();
  }

  /// Remove saved Gemini API key.
  Future<void> clearApiKey() async {
    _apiKey = '';
    await _secureStorage.delete(key: _apiKeyStorageKey);
    notifyListeners();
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
}
