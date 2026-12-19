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
/// work immediately out of the box without a live backend.
class MockProfileRepository implements ProfileRepository {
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
    return await _storage.saveProfile(normalized);
  }

  @override
  Future<List<UserProfileConfig>> listSeededProfiles() async {
    await _ensureInitialized();
    return List.unmodifiable(_seedRecords);
  }
}
