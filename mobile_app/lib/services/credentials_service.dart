import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over encrypted key-value storage so [CredentialsService]
/// can be cleanly unit-tested without Android Keystore channels.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureKeyValueStore({
    this._storage = const FlutterSecureStorage(),
  });

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Centralized encrypted credentials registry for Developer Mode (#27).
/// Holds Gemini Vision (#6), Sarvam AI TTS (#26), and Supabase client config (#16).
/// Never stores plaintext keys in JSON or commits secrets into source code.
class CredentialsService extends ChangeNotifier {
  static const String keyGeminiApiKey = 'sp_gemini_api_key';
  static const String keySarvamApiKey = 'sp_sarvam_api_key';
  static const String keySarvamLanguage = 'sp_sarvam_language';
  static const String keySarvamSpeaker = 'sp_sarvam_speaker';
  static const String keySupabaseUrl = 'sp_supabase_url';
  static const String keySupabaseAnonKey = 'sp_supabase_anon_key';
  static const String keySupabaseCloudEnabled = 'sp_supabase_cloud_enabled';

  /// Legacy key used by PR #24 ProfileSettingsService before centralization.
  static const String legacyGeminiStorageKey = 'sensory_pin_gemini_api_key';

  static const String defaultSarvamLanguage = 'en-IN';
  static const String defaultSarvamSpeaker = 'anushka';

  static const Map<String, String> supportedSarvamLanguages = {
    'en-IN': 'English (India)',
    'hi-IN': 'Hindi',
    'ml-IN': 'Malayalam',
    'ta-IN': 'Tamil',
    'kn-IN': 'Kannada',
    'te-IN': 'Telugu',
  };

  final SecureKeyValueStore _store;
  final String _envGemini;
  final String _envSarvam;
  final String _envSupabaseUrl;
  final String _envSupabaseAnonKey;

  String _storedGemini = '';
  String _storedSarvam = '';
  String _sarvamLanguage = defaultSarvamLanguage;
  String _sarvamSpeaker = defaultSarvamSpeaker;
  String _storedSupabaseUrl = '';
  String _storedSupabaseAnonKey = '';
  bool _supabaseCloudEnabled = false;
  bool _isLoaded = false;

  CredentialsService({
    SecureKeyValueStore? store,
    String? envGeminiKey,
    String? envSarvamKey,
    String? envSupabaseUrl,
    String? envSupabaseAnonKey,
  })  : _store = store ?? const FlutterSecureKeyValueStore(),
        _envGemini =
            envGeminiKey ?? const String.fromEnvironment('GEMINI_API_KEY'),
        _envSarvam =
            envSarvamKey ?? const String.fromEnvironment('SARVAM_API_KEY'),
        _envSupabaseUrl =
            envSupabaseUrl ?? const String.fromEnvironment('SUPABASE_URL'),
        _envSupabaseAnonKey = envSupabaseAnonKey ??
            const String.fromEnvironment('SUPABASE_ANON_KEY');

  bool get isLoaded => _isLoaded;

  String get geminiApiKey =>
      _storedGemini.isNotEmpty ? _storedGemini : _envGemini.trim();
  String get sarvamApiKey =>
      _storedSarvam.isNotEmpty ? _storedSarvam : _envSarvam.trim();
  String get sarvamLanguageCode => _sarvamLanguage;
  String get sarvamSpeaker => _sarvamSpeaker;
  String get supabaseUrl =>
      _storedSupabaseUrl.isNotEmpty ? _storedSupabaseUrl : _envSupabaseUrl.trim();
  String get supabaseAnonKey => _storedSupabaseAnonKey.isNotEmpty
      ? _storedSupabaseAnonKey
      : _envSupabaseAnonKey.trim();
  bool get supabaseCloudEnabled => _supabaseCloudEnabled;

  String get storedGeminiApiKey => _storedGemini;
  String get storedSarvamApiKey => _storedSarvam;
  String get storedSupabaseUrl => _storedSupabaseUrl;
  String get storedSupabaseAnonKey => _storedSupabaseAnonKey;

  bool get hasGeminiKey => geminiApiKey.isNotEmpty;
  bool get hasSarvamKey => sarvamApiKey.isNotEmpty;
  bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !looksLikeServiceRoleKey(supabaseAnonKey);

  bool get isGeminiFromEnv => _storedGemini.isEmpty && _envGemini.trim().isNotEmpty;
  bool get isSarvamFromEnv => _storedSarvam.isEmpty && _envSarvam.trim().isNotEmpty;
  bool get isSupabaseFromEnv =>
      (_storedSupabaseUrl.isEmpty && _envSupabaseUrl.trim().isNotEmpty) ||
      (_storedSupabaseAnonKey.isEmpty && _envSupabaseAnonKey.trim().isNotEmpty);

  /// Detect accidental pasting of a privileged Supabase `service_role` key.
  static bool looksLikeServiceRoleKey(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('sb_secret_')) return true;
    final parts = trimmed.split('.');
    if (parts.length == 3) {
      try {
        final normalized = base64Url.normalize(parts[1]);
        final payload = utf8.decode(base64Url.decode(normalized));
        final decoded = jsonDecode(payload);
        if (decoded is Map &&
            decoded['role']?.toString().toLowerCase() == 'service_role') {
          return true;
        }
      } catch (_) {
        // Ignore malformed JWTs during typing
      }
    }
    return false;
  }

  /// Basic URL sanity check for Supabase project URLs.
  static bool isValidSupabaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return true;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<void> load() async {
    try {
      var gemini = (await _store.read(keyGeminiApiKey))?.trim() ?? '';
      if (gemini.isEmpty) {
        final legacy = (await _store.read(legacyGeminiStorageKey))?.trim() ?? '';
        if (legacy.isNotEmpty) {
          gemini = legacy;
          await _store.write(keyGeminiApiKey, legacy);
          await _store.delete(legacyGeminiStorageKey);
        }
      }
      _storedGemini = gemini;
      _storedSarvam = (await _store.read(keySarvamApiKey))?.trim() ?? '';
      final lang = (await _store.read(keySarvamLanguage))?.trim() ?? '';
      _sarvamLanguage = supportedSarvamLanguages.containsKey(lang)
          ? lang
          : defaultSarvamLanguage;
      final speaker = (await _store.read(keySarvamSpeaker))?.trim() ?? '';
      _sarvamSpeaker = speaker.isNotEmpty ? speaker : defaultSarvamSpeaker;
      _storedSupabaseUrl = (await _store.read(keySupabaseUrl))?.trim() ?? '';
      final anon = (await _store.read(keySupabaseAnonKey))?.trim() ?? '';
      _storedSupabaseAnonKey = looksLikeServiceRoleKey(anon) ? '' : anon;
      _supabaseCloudEnabled =
          ((await _store.read(keySupabaseCloudEnabled))?.trim() ?? 'false') ==
              'true';
    } catch (e) {
      debugPrint('[Credentials] Failed to load secure credentials: $e');
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _writeOrDelete(String key, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      await _store.delete(key);
    } else {
      await _store.write(key, trimmed);
    }
  }

  Future<void> saveCredentials({
    String? geminiApiKey,
    String? sarvamApiKey,
    String? sarvamLanguageCode,
    String? sarvamSpeaker,
    String? supabaseUrl,
    String? supabaseAnonKey,
    bool? supabaseCloudEnabled,
  }) async {
    if (geminiApiKey != null) {
      _storedGemini = geminiApiKey.trim();
      await _writeOrDelete(keyGeminiApiKey, _storedGemini);
    }
    if (sarvamApiKey != null) {
      _storedSarvam = sarvamApiKey.trim();
      await _writeOrDelete(keySarvamApiKey, _storedSarvam);
    }
    if (sarvamLanguageCode != null &&
        supportedSarvamLanguages.containsKey(sarvamLanguageCode)) {
      _sarvamLanguage = sarvamLanguageCode;
      await _store.write(keySarvamLanguage, _sarvamLanguage);
    }
    if (sarvamSpeaker != null && sarvamSpeaker.trim().isNotEmpty) {
      _sarvamSpeaker = sarvamSpeaker.trim();
      await _store.write(keySarvamSpeaker, _sarvamSpeaker);
    }
    if (supabaseUrl != null) {
      _storedSupabaseUrl = supabaseUrl.trim();
      await _writeOrDelete(keySupabaseUrl, _storedSupabaseUrl);
    }
    if (supabaseAnonKey != null) {
      final candidate = supabaseAnonKey.trim();
      if (looksLikeServiceRoleKey(candidate)) {
        throw ArgumentError(
          'Supabase service_role keys are forbidden in the mobile app. Use the public anon key only.',
        );
      }
      _storedSupabaseAnonKey = candidate;
      await _writeOrDelete(keySupabaseAnonKey, _storedSupabaseAnonKey);
    }
    if (supabaseCloudEnabled != null) {
      _supabaseCloudEnabled = supabaseCloudEnabled;
      await _store.write(
        keySupabaseCloudEnabled,
        _supabaseCloudEnabled ? 'true' : 'false',
      );
    }
    notifyListeners();
  }

  /// Clear all stored runtime keys (panic wipe for shared demo phones).
  Future<void> clearAllCredentials() async {
    _storedGemini = '';
    _storedSarvam = '';
    _sarvamLanguage = defaultSarvamLanguage;
    _sarvamSpeaker = defaultSarvamSpeaker;
    _storedSupabaseUrl = '';
    _storedSupabaseAnonKey = '';
    _supabaseCloudEnabled = false;

    for (final key in [
      keyGeminiApiKey,
      keySarvamApiKey,
      keySarvamLanguage,
      keySarvamSpeaker,
      keySupabaseUrl,
      keySupabaseAnonKey,
      keySupabaseCloudEnabled,
      legacyGeminiStorageKey,
    ]) {
      await _store.delete(key);
    }
    notifyListeners();
  }
}
