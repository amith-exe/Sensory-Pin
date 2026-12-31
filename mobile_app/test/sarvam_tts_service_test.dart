import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sensory_pin_app/services/sarvam_tts_service.dart';

void main() {
  test('decodes base64 WAV on HTTP 200 and invokes wavPlayer', () async {
    Uint8List? playedBytes;
    final sampleWav = Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 4]);
    final client = MockClient((request) async {
      expect(request.headers['api-subscription-key'], 'test-sarvam-key');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['target_language_code'], 'en-IN');
      expect(body['model'], SarvamTtsService.defaultModel);
      return http.Response(
        jsonEncode({'audios': [base64Encode(sampleWav)]}),
        200,
      );
    });

    final service = SarvamTtsService(
      client: client,
      wavPlayer: (bytes) async {
        playedBytes = bytes;
        return true;
      },
    );

    final ok = await service.speak(
      apiKey: 'test-sarvam-key',
      text: 'Chair ahead on your left.',
      silentMode: false,
    );

    expect(ok, isTrue);
    expect(playedBytes, sampleWav);
  });

  test('returns false on HTTP error or missing key for offline fallback', () async {
    final client = MockClient((_) async => http.Response('Unauthorized', 401));
    final service = SarvamTtsService(
      client: client,
      wavPlayer: (_) async => true,
    );

    expect(
      await service.speak(apiKey: '', text: 'Hello', silentMode: false),
      isFalse,
    );
    expect(
      await service.speak(apiKey: 'bad', text: 'Hello', silentMode: false),
      isFalse,
    );
  });

  test('strictly blocks audio in silentMode (Deaf-Blind guard)', () async {
    var networkCalled = false;
    final client = MockClient((_) async {
      networkCalled = true;
      return http.Response('{}', 200);
    });
    final service = SarvamTtsService(
      client: client,
      wavPlayer: (_) async => true,
    );

    final played = await service.speak(
      apiKey: 'valid-key',
      text: 'Obstacle ahead',
      silentMode: true,
    );
    expect(played, isFalse);
    expect(networkCalled, isFalse);
  });
}
