import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/app_config.dart';
import 'profile_storage_service.dart';

/// Swappable repository contract for Caretaker <-> Wearer profile lookup and linking.
/// Implement this interface with a REST/Firestore/Supabase backend without changing UI screens.
abstract class ProfileRepository {
  Future<UserProfileConfig> loadActiveProfile();
  Future<bool> saveActiveProfile(UserProfileConfig config);
  Future<UserProfileConfig?> getProfileByUserEmail(String userEmail);
  Future<UserProfileConfig?> getProfileByCaretakerEmail(String caretakerEmail);
  Future<bool> saveProfileLink(UserProfileConfig config);
  Future<List<UserProfileConfig>> listSeededProfiles();
}

/// Local JSON + pre-seeded mock repository so User Mode and Caretaker Mode
/// work immediately offline and preserve assigned Caretaker <-> User links across restarts.
class MockProfileRepository implements ProfileRepository {
  static const String _linksFileName = 'saved_profiles.json';

  final ProfileStorageService _storage;
  final Map<String, UserProfileConfig> _byUserEmail = {};
  final Map<String, UserProfileConfig> _byCaretakerEmail = {};
  bool _initialized = false;

  MockProfileRepository({ProfileStorageService? storage})
      : _storage = storage ?? ProfileStorageService();

  static final List<UserProfileConfig> _seedRecords = [
    const UserProfileConfig(
      activeRole: UserRole.wearer,
      authProvider: AuthProviderType.google,
      wearerName: 'Ananya',
      userEmail: 'user@gmail.com',
      caretakerEmail: 'caretaker@gmail.com',
      caretakerPin: '1234',
      isProfileAssigned: true,
      activeProfile: AssistiveProfile.navigation,
      dangerThresholdCm: 50.0,
      cautionThresholdCm: 100.0,
      hapticsEnabled: true,
      ttsEnabled: true,
      ttsSpeechRate: 0.50,
      caregiverPhone: '+919876543210',
      hasCompletedSetup: true,
    ),
    const UserProfileConfig(
      activeRole: UserRole.wearer,
      authProvider: AuthProviderType.google,
      wearerName: 'Sid',
      userEmail: 'sid@gmail.com',
      caretakerEmail: 'sid@gmail.com',
      caretakerPin: '1234',
      isProfileAssigned: true,
      activeProfile: AssistiveProfile.deafBlind,
      dangerThresholdCm: 45.0,
      cautionThresholdCm: 100.0,
      hapticsEnabled: true,
      ttsEnabled: false,
      ttsSpeechRate: 0.50,
      caregiverPhone: '+919876543210',
      hasCompletedSetup: true,
    ),
  ];

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;

    for (final seed in _seedRecords) {
      _indexRecord(seed);
    }

    await _loadPersistedLinks();

    final saved = await _storage.loadProfile();
    if (saved.isProfileAssigned ||
        saved.hasCaretakerEmail ||
        saved.hasUserEmail) {
      _indexRecord(saved);
    }
  }

  void _indexRecord(UserProfileConfig config) {
    final uEmail = config.userEmail.trim().toLowerCase();
    final cEmail = config.caretakerEmail.trim().toLowerCase();
    if (uEmail.isNotEmpty) {
      _byUserEmail[uEmail] = config;
    }
    if (cEmail.isNotEmpty) {
      _byCaretakerEmail[cEmail] = config;
    }
  }

  Future<void> _loadPersistedLinks() async {
    try {
      if (!kIsWeb && !Platform.isAndroid && _storage.directoryProvider == null && _storage.filePath == null) {
        return;
      }
      final dir = await _storage.resolveStorageDirectory();
      if (dir == null) return;
      final file = File('${dir.path}${Platform.pathSeparator}$_linksFileName');
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            _indexRecord(
              UserProfileConfig.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('[ProfileRepo] Failed loading persisted links: $e');
    }
  }

  Future<void> _persistLinks() async {
    try {
      if (!kIsWeb && !Platform.isAndroid && _storage.directoryProvider == null && _storage.filePath == null) {
        return;
      }
      final dir = await _storage.resolveStorageDirectory();
      if (dir == null) return;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File('${dir.path}${Platform.pathSeparator}$_linksFileName');
      final unique = <String, UserProfileConfig>{};
      for (final entry in [..._byCaretakerEmail.values, ..._byUserEmail.values]) {
        final key =
            '${entry.caretakerEmail.toLowerCase()}|${entry.userEmail.toLowerCase()}';
        unique[key] = entry;
      }
      // Do not persist plaintext Gemini API keys in saved_profiles.json
      final encoded = jsonEncode(
        unique.values
            .map((p) => p.toJson(includeSensitiveFields: false))
            .toList(),
      );
      await file.writeAsString(encoded, flush: true);
    } catch (e) {
      debugPrint('[ProfileRepo] Failed persisting links: $e');
    }
  }

  @override
  Future<UserProfileConfig> loadActiveProfile() async {
    await _ensureInitialized();
    return await _storage.loadProfile();
  }

  @override
  Future<bool> saveActiveProfile(UserProfileConfig config) async {
    await _ensureInitialized();
    _indexRecord(config);
    return await _storage.saveProfile(config);
  }

  @override
  Future<UserProfileConfig?> getProfileByUserEmail(String userEmail) async {
    await _ensureInitialized();
    final key = userEmail.trim().toLowerCase();
    if (key.isEmpty) return null;
    return _byUserEmail[key];
  }

  @override
  Future<UserProfileConfig?> getProfileByCaretakerEmail(
    String caretakerEmail,
  ) async {
    await _ensureInitialized();
    final key = caretakerEmail.trim().toLowerCase();
    if (key.isEmpty) return null;
    return _byCaretakerEmail[key];
  }

  @override
  Future<bool> saveProfileLink(UserProfileConfig config) async {
    await _ensureInitialized();
    final normalized = config.copyWith(
      userEmail: config.userEmail.trim().toLowerCase(),
      caretakerEmail: config.caretakerEmail.trim().toLowerCase(),
      isProfileAssigned: true,
      hasCompletedSetup: true,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _indexRecord(normalized);
    await _persistLinks();
    return await _storage.saveProfile(normalized);
  }

  @override
  Future<List<UserProfileConfig>> listSeededProfiles() async {
    await _ensureInitialized();
    return List.unmodifiable(_seedRecords);
  }
}
