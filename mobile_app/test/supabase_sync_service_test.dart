import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/models/location_log_entry.dart';
import 'package:sensory_pin_app/services/credentials_service.dart';
import 'package:sensory_pin_app/services/supabase_sync_service.dart';

class _MemStore implements SecureKeyValueStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

void main() {
  String anonJwt() {
    final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
    final p = base64Url.encode(utf8.encode('{"role":"anon"}'));
    return '$h.$p.sig';
  }

  test('stays inert when cloud sync is disabled', () async {
    var called = false;
    final creds = CredentialsService(store: _MemStore());
    await creds.load();
    final sync = SupabaseSyncService(
      credentials: creds,
      client: MockClient((_) async {
        called = true;
        return http.Response('', 201);
      }),
    );

    expect(sync.isCloudSyncActive, isFalse);
    expect(
      await sync.syncProfile(
        profile: const UserProfileConfig(),
        caretakerId: 'c1',
      ),
      isFalse,
    );
    expect(called, isFalse);
  });

  test('posts telemetry & SOS payloads when explicitly enabled', () async {
    final captured = <String>[];
    final creds = CredentialsService(store: _MemStore());
    await creds.load();
    await creds.saveCredentials(
      supabaseUrl: 'https://demo.supabase.co',
      supabaseAnonKey: anonJwt(),
      supabaseCloudEnabled: true,
    );

    final sync = SupabaseSyncService(
      credentials: creds,
      client: MockClient((req) async {
        captured.add(req.url.path);
        return http.Response('', 201);
      }),
    );

    final entry = LocationLogEntry(
      id: 'e1',
      latitude: 9.93,
      longitude: 76.26,
      timestamp: DateTime.now(),
      eventType: LocationEventType.sos,
      statusLabel: 'SOS Active',
    );

    expect(
      await sync.pushTelemetry(
        userId: 'u1',
        isPinConnected: true,
        inputSource: 'esp32_usb',
        latestDistanceMm: 350,
        alertLevel: AlertLevel.danger,
        latestLocation: entry,
      ),
      isTrue,
    );
    expect(
      await sync.pushSosEvent(userId: 'u1', entry: entry),
      isTrue,
    );
    expect(captured, ['/rest/v1/device_telemetry', '/rest/v1/sos_events']);
  });
}
