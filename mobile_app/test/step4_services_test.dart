import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/controllers/perception_controller.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/services/call_service.dart';
import 'package:sensory_pin_app/services/gemini_vision_service.dart';
import 'package:sensory_pin_app/services/google_auth_service.dart';
import 'package:sensory_pin_app/services/nav_cue_parser.dart';
import 'package:sensory_pin_app/services/nav_notification_service.dart';
import 'package:sensory_pin_app/services/profile_repository.dart';
import 'package:sensory_pin_app/services/profile_storage_service.dart';
import 'package:sensory_pin_app/services/tts_service.dart';

class _InMemoryStorage extends ProfileStorageService {
  UserProfileConfig _config = const UserProfileConfig();

  @override
  Future<UserProfileConfig> loadProfile() async => _config;

  @override
  Future<bool> saveProfile(UserProfileConfig config) async {
    _config = config;
    return true;
  }
}

class _FakeCallService extends CallService {
  final StreamController<NativeCallEvent> controller =
      StreamController<NativeCallEvent>.broadcast();
  bool answered = false;
  bool ended = false;
  String? sosCalledNumber;

  @override
  Stream<NativeCallEvent> get callEvents => controller.stream;

  @override
  Future<bool> hasPhonePermission() async => true;

  @override
  Future<bool> answerCall() async {
    answered = true;
    return true;
  }

  @override
  Future<bool> rejectOrEndCall() async {
    ended = true;
    return true;
  }

  @override
  Future<bool> triggerSosCall(String phoneNumber) async {
    sosCalledNumber = phoneNumber;
    return true;
  }
}

class _FakeNavNotificationService extends NavNotificationService {
  final StreamController<NavCue> controller =
      StreamController<NavCue>.broadcast();

  @override
  Stream<NavCue> get cueStream => controller.stream;

  @override
  Future<void> startListening() async {}

  @override
  Future<bool> isNotificationAccessGranted() async => true;
}

class _FakeGeminiService extends GeminiVisionService {
  String nextResponse = 'Clear hallway ahead. Doorway on left.';
  String? lastApiKey;
  int? lastDistanceMm;

  @override
  Future<String> describeScene({
    required String apiKey,
    Uint8List? imageBytes,
    int? distanceMm,
    List<String> detectedLabels = const [],
  }) async {
    lastApiKey = apiKey;
    lastDistanceMm = distanceMm;
    return nextResponse;
  }
}

class _FakeTtsService extends TtsService {
  final List<String> spoken = [];
  int stopCount = 0;

  @override
  Future<void> speak(String text, {double speechRate = 0.50}) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

class _FakeGoogleAuthService extends GoogleAuthService {
  @override
  Future<GoogleAuthResult> signInWithGoogle() async {
    return const GoogleAuthResult(
      success: true,
      email: 'google.caretaker@gmail.com',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NavCueParser Google Maps notification parsing', () {
    test('parses left, right, u-turn, straight, and arrived cues', () {
      final left = NavCueParser.parse(
        title: '40 m',
        text: 'Turn left onto MG Road',
      );
      expect(left?.direction, NavDirection.left);
      expect(left?.distanceMeters, 40);

      final right = NavCueParser.parse(
        title: '0.2 km',
        text: 'Turn right',
      );
      expect(right?.direction, NavDirection.right);
      expect(right?.distanceMeters, 200);

      final uTurn = NavCueParser.parse(
        title: '100 ft',
        text: 'Make a U-turn',
      );
      expect(uTurn?.direction, NavDirection.left);
      expect(uTurn?.distanceMeters, 30);

      final straight = NavCueParser.parse(
        title: 'Continue straight',
        text: '120 m',
      );
      expect(straight?.direction, NavDirection.straight);

      final arrived = NavCueParser.parse(
        title: 'You have arrived at your destination',
        text: '',
      );
      expect(arrived?.direction, NavDirection.arrived);

      expect(
        NavCueParser.parse(
          title: 'Battery low',
          text: '15%',
        ),
        isNull,
      );
    });
  });

  group('Step 4 native service wiring in PerceptionController', () {
    test('routes native calls, maps, Gemini, TTS, SOS & Deaf-Blind silence',
        () async {
      final callService = _FakeCallService();
      final navService = _FakeNavNotificationService();
      final geminiService = _FakeGeminiService();
      final ttsService = _FakeTtsService();

      final controller = PerceptionController(
        profileStorage: _InMemoryStorage(),
        callService: callService,
        navService: navService,
        geminiService: geminiService,
        ttsService: ttsService,
      );
      await controller.ready;

      expect(controller.hasPhonePermission, isTrue);
      expect(controller.hasMapNavAccess, isTrue);

      await controller.assignUserProfile(
        wearerName: 'Ananya',
        assistiveProfile: AssistiveProfile.navigation,
        dangerThresholdCm: 50.0,
        cautionThresholdCm: 100.0,
        caregiverPhone: '+919876543210',
        geminiApiKey: 'test-gemini-key',
        caretakerPin: '1234',
      );

      // Map turn stream updates activeNavCue and vibration pattern
      navService.controller.add(
        NavCue(direction: NavDirection.left, instruction: 'Turn left in 25 m'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.activeNavCue?.direction, NavDirection.left);
      expect(controller.lastVibrationPattern, contains('NAV:LEFT'));

      // Incoming call stream sets ringing and dispatches answer/end to CallService
      callService.controller.add(
        const NativeCallEvent(status: CallStatus.ringing, caller: 'Mom'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.callStatus, CallStatus.ringing);
      expect(controller.callerLabel, 'Mom');

      await controller.answerIncomingCall();
      expect(callService.answered, isTrue);
      expect(controller.callStatus, CallStatus.active);

      await controller.rejectOrEndCall();
      expect(callService.ended, isTrue);
      expect(controller.callStatus, CallStatus.idle);

      // Gemini Describe speaks in Navigation mode
      controller.setSimulatedDistanceCm(80.0);
      await controller.describeCurrentScene();
      expect(geminiService.lastApiKey, 'test-gemini-key');
      expect(geminiService.lastDistanceMm, 800);
      expect(
        controller.geminiState.lastDescription,
        'Clear hallway ahead. Doorway on left.',
      );
      expect(ttsService.spoken, ['Clear hallway ahead. Doorway on left.']);

      // Deaf-Blind strictly suppresses TTS
      await controller.setAssistiveProfile(AssistiveProfile.deafBlind);
      await controller.describeCurrentScene();
      expect(ttsService.spoken.length, 1);

      // Caretaker SOS triggers CallService.triggerSosCall
      await controller.triggerSosAlert();
      expect(callService.sosCalledNumber, '+919876543210');

      await callService.controller.close();
      await navService.controller.close();
      controller.dispose();
    });

    test('supports Google Auth sign-in, wearer email link, and backend payload export',
        () async {
      final storage = _InMemoryStorage();
      final controller = PerceptionController(
        profileStorage: storage,
        googleAuthService: _FakeGoogleAuthService(),
      );
      await controller.ready;

      final auth = await controller.signInWithGoogle();
      expect(auth.success, isTrue);
      expect(controller.caretakerEmail, 'google.caretaker@gmail.com');
      expect(controller.profile.authProvider, AuthProviderType.google);

      await controller.assignUserProfile(
        wearerName: 'Ananya',
        userEmail: 'ananya@gmail.com',
        assistiveProfile: AssistiveProfile.deafBlind,
        dangerThresholdCm: 45.0,
        cautionThresholdCm: 95.0,
        caregiverPhone: '+919876543210',
        geminiApiKey: 'key-123',
        caretakerPin: '1234',
      );

      final payload = controller.exportBackendPayload();
      expect(payload['schemaVersion'], '1.0');
      expect(payload['caretaker']['email'], 'google.caretaker@gmail.com');
      expect(payload['caretaker']['authProvider'], 'google');
      expect(payload['wearer']['name'], 'Ananya');
      expect(payload['wearer']['email'], 'ananya@gmail.com');
      expect(payload['wearer']['assignedProfile'], 'deafBlind');
      expect(payload['thresholds']['dangerCm'], 45.0);
      expect(payload['feedback']['effectiveTtsEnabled'], isFalse);

      // Wearer links using only their userEmail (and seeded accounts also work)
      final linked = await controller.signInWithUserEmail('ananya@gmail.com');
      expect(linked, isTrue);
      expect(controller.activeRole, UserRole.wearer);
      expect(controller.isSettingsLocked, isTrue);

      final seededLinked = await controller.signInWithUserEmail('sid@gmail.com');
      expect(seededLinked, isTrue);
      expect(controller.wearerName, 'Sid');
      expect(controller.isDeafBlindMode, isTrue);

      final repo = MockProfileRepository(storage: storage);
      final seeds = await repo.listSeededProfiles();
      expect(seeds.length, greaterThanOrEqualTo(2));

      controller.dispose();
    });
  });
}
