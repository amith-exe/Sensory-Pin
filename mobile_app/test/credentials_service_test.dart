import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/services/credentials_service.dart';

class _InMemoryStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }
}

void main() {
  String fakeJwt(String role) {
    final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
    final payload = base64Url.encode(utf8.encode('{"role":"$role"}'));
    return '$header.$payload.sig';
  }

  test('saves, loads, and clears credentials in encrypted store', () async {
    final store = _InMemoryStore();
    final service = CredentialsService(
      store: store,
      envGeminiKey: '',
      envSarvamKey: '',
      envSupabaseUrl: '',
      envSupabaseAnonKey: '',
    );
    await service.load();
    expect(service.hasGeminiKey, isFalse);
    expect(service.hasSarvamKey, isFalse);
    expect(service.hasSupabaseConfig, isFalse);

    await service.saveCredentials(
      geminiApiKey: 'gem-123',
      sarvamApiKey: 'srv-456',
      sarvamLanguageCode: 'ml-IN',
      supabaseUrl: 'https://demo.supabase.co',
      supabaseAnonKey: fakeJwt('anon'),
      supabaseCloudEnabled: true,
    );

    expect(service.geminiApiKey, 'gem-123');
    expect(service.sarvamApiKey, 'srv-456');
    expect(service.sarvamLanguageCode, 'ml-IN');
    expect(service.hasSupabaseConfig, isTrue);
    expect(service.supabaseCloudEnabled, isTrue);

    await service.clearAllCredentials();
    expect(service.hasGeminiKey, isFalse);
    expect(service.hasSarvamKey, isFalse);
    expect(service.hasSupabaseConfig, isFalse);
    expect(service.supabaseCloudEnabled, isFalse);
  });

  test('falls back to --dart-define env values when nothing stored', () async {
    final store = _InMemoryStore();
    final service = CredentialsService(
      store: store,
      envGeminiKey: 'env-gem',
      envSarvamKey: 'env-srv',
      envSupabaseUrl: 'https://env.supabase.co',
      envSupabaseAnonKey: fakeJwt('anon'),
    );
    await service.load();

    expect(service.geminiApiKey, 'env-gem');
    expect(service.isGeminiFromEnv, isTrue);
    expect(service.sarvamApiKey, 'env-srv');
    expect(service.isSarvamFromEnv, isTrue);
    expect(service.isSupabaseFromEnv, isTrue);
  });

  test('rejects Supabase service_role and sb_secret_ keys', () async {
    final serviceRoleJwt = fakeJwt('service_role');
    expect(CredentialsService.looksLikeServiceRoleKey(serviceRoleJwt), isTrue);
    expect(CredentialsService.looksLikeServiceRoleKey('sb_secret_abc'), isTrue);
    expect(CredentialsService.looksLikeServiceRoleKey(fakeJwt('anon')), isFalse);

    final service = CredentialsService(store: _InMemoryStore());
    await service.load();
    await expectLater(
      () => service.saveCredentials(supabaseAnonKey: serviceRoleJwt),
      throwsArgumentError,
    );
  });

  test('migrates legacy sensory_pin_gemini_api_key transparently', () async {
    final store = _InMemoryStore();
    store.data[CredentialsService.legacyGeminiStorageKey] = 'legacy-key';

    final service = CredentialsService(
      store: store,
      envGeminiKey: '',
    );
    await service.load();

    expect(service.geminiApiKey, 'legacy-key');
    expect(store.data[CredentialsService.keyGeminiApiKey], 'legacy-key');
    expect(store.data[CredentialsService.legacyGeminiStorageKey], isNull);
  });
}
