import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/controllers/perception_controller.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/services/profile_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UserProfileConfig & AlertLevel', () {
    test('has expected default values', () {
      const config = UserProfileConfig();
      expect(config.activeProfile, AssistiveProfile.navigation);
      expect(config.dangerThresholdCm, 50.0);
      expect(config.cautionThresholdCm, 100.0);
      expect(config.hapticsEnabled, isTrue);
      expect(config.ttsEnabled, isTrue);
      expect(config.ttsSpeechRate, 0.50);
      expect(config.caregiverPhone, '');
      expect(config.geminiApiKey, '');
      expect(config.hasCompletedSetup, isFalse);
      expect(config.effectiveTtsEnabled, isTrue);
    });

    test('deafBlind profile disables effectiveTtsEnabled', () {
      const config = UserProfileConfig(
        activeProfile: AssistiveProfile.deafBlind,
        ttsEnabled: true,
      );
      expect(config.isDeafBlind, isTrue);
      expect(config.effectiveTtsEnabled, isFalse);
    });

    test('AlertLevel.fromDistanceMm respects default and custom thresholds', () {
      expect(AlertLevel.fromDistanceMm(0), AlertLevel.unknown);
      expect(AlertLevel.fromDistanceMm(490), AlertLevel.danger);
      expect(AlertLevel.fromDistanceMm(500), AlertLevel.caution);
      expect(AlertLevel.fromDistanceMm(1000), AlertLevel.safe);

      expect(
        AlertLevel.fromDistanceMm(
          750,
          dangerThresholdCm: 80.0,
          cautionThresholdCm: 140.0,
        ),
        AlertLevel.danger,
      );
      expect(
        AlertLevel.fromDistanceMm(
          1200,
          dangerThresholdCm: 80.0,
          cautionThresholdCm: 140.0,
        ),
        AlertLevel.caution,
      );
    });

    test('JSON round-trip preserves all fields', () {
      const original = UserProfileConfig(
        activeProfile: AssistiveProfile.deafBlind,
        dangerThresholdCm: 65.0,
        cautionThresholdCm: 130.0,
        hapticsEnabled: false,
        ttsEnabled: false,
        ttsSpeechRate: 0.85,
        caregiverPhone: '+919876543210',
        geminiApiKey: 'test-key-123',
        hasCompletedSetup: true,
      );

      final parsed = UserProfileConfig.fromJson(original.toJson());
      expect(parsed, original);
    });
  });

  group('ProfileStorageService', () {
    late Directory tempDir;
    late ProfileStorageService storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sensory_pin_test_');
      storage = ProfileStorageService(directoryProvider: () async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns defaults when profile_config.json does not exist', () async {
      final loaded = await storage.loadProfile();
      expect(loaded, const UserProfileConfig());
    });

    test('saves and loads profile_config.json locally', () async {
      const custom = UserProfileConfig(
        activeProfile: AssistiveProfile.deafBlind,
        dangerThresholdCm: 45.0,
        cautionThresholdCm: 110.0,
        hapticsEnabled: true,
        ttsEnabled: false,
        ttsSpeechRate: 0.70,
        caregiverPhone: '+911234567890',
        geminiApiKey: 'local-gemini-key',
        hasCompletedSetup: true,
      );

      final saved = await storage.saveProfile(custom);
      expect(saved, isTrue);

      final file = File('${tempDir.path}${Platform.pathSeparator}profile_config.json');
      expect(await file.exists(), isTrue);

      final reloaded = await storage.loadProfile();
      expect(reloaded, custom);
    });

    test('recovers gracefully from corrupt JSON', () async {
      final file = File('${tempDir.path}${Platform.pathSeparator}profile_config.json');
      await file.writeAsString('{corrupt-json');

      final loaded = await storage.loadProfile();
      expect(loaded, const UserProfileConfig());
    });
  });

  group('PerceptionController Step 1 State & Switch Routing', () {
    late Directory tempDir;
    late ProfileStorageService storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('sensory_pin_ctrl_');
      storage = ProfileStorageService(directoryProvider: () async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('loads persisted profile and updates thresholds reactively', () async {
      await storage.saveProfile(
        const UserProfileConfig(
          dangerThresholdCm: 70.0,
          cautionThresholdCm: 120.0,
          hapticsEnabled: false,
        ),
      );

      final controller = PerceptionController(profileStorage: storage);
      await controller.ready;

      expect(controller.isProfileLoaded, isTrue);
      expect(controller.hapticsEnabled, isFalse);

      controller.setSimulatedDistanceCm(60.0);
      expect(controller.alertLevel, AlertLevel.danger);

      await controller.updateProfile(
        dangerThresholdCm: 40.0,
        cautionThresholdCm: 90.0,
        hapticsEnabled: true,
        hasCompletedSetup: true,
      );
      expect(controller.alertLevel, AlertLevel.caution);
      expect(controller.hapticsEnabled, isTrue);
      expect(controller.profile.hasCompletedSetup, isTrue);

      controller.dispose();
    });

    test('deafBlind mode guarantees zero TTS speech output', () async {
      final spokenTexts = <String>[];
      final controller = PerceptionController(
        profileStorage: storage,
        onGeminiDescribeHook: (bytes, distMm) async => 'Open doorway ahead.',
        onSpeakHook: (text, rate) async {
          spokenTexts.add(text);
        },
      );
      await controller.ready;

      await controller.updateProfile(
        activeProfile: AssistiveProfile.deafBlind,
        ttsEnabled: true,
      );
      expect(controller.effectiveTtsEnabled, isFalse);

      await controller.describeCurrentScene();
      expect(controller.geminiState.lastDescription, 'Open doorway ahead.');
      expect(spokenTexts, isEmpty);

      await controller.updateProfile(
        activeProfile: AssistiveProfile.navigation,
      );
      await controller.repeatLastGeminiDescription();
      expect(spokenTexts, ['Open doorway ahead.']);

      controller.dispose();
    });

    test('handles Gemini missing key error when no hook is wired', () async {
      final controller = PerceptionController(profileStorage: storage);
      await controller.ready;

      await controller.describeCurrentScene();
      expect(controller.geminiState.isLoading, isFalse);
      expect(controller.geminiState.error, isNotNull);

      controller.dispose();
    });

    test('routes HardwareSwitchEvent across Call, Speech, and Idle priorities',
        () async {
      var answered = false;
      var ended = false;
      var muteCount = 0;
      var sosCount = 0;
      var stoppedSpeech = false;
      final navEvents = <NavDirection>[];
      final completer = Completer<void>();

      final controller = PerceptionController(
        profileStorage: storage,
        onAnswerCallHook: () async => answered = true,
        onRejectOrEndCallHook: () async => ended = true,
        onToggleCallMuteHook: (_) async => muteCount++,
        onSosAlertHook: () async => sosCount++,
        onNavVibrationHook: (dir) async => navEvents.add(dir),
        onGeminiDescribeHook: (bytes, distMm) async => 'Clear hallway.',
        onStopSpeechHook: () async {
          stoppedSpeech = true;
          if (!completer.isCompleted) completer.complete();
        },
        onSpeakHook: (text, rate) => completer.future,
      );
      await controller.ready;

      // Idle: Switch 2 cycles profile
      expect(controller.activeProfile, AssistiveProfile.navigation);
      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.mode),
      );
      expect(controller.activeProfile, AssistiveProfile.deafBlind);

      // Cycle back to Navigation
      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.mode),
      );
      expect(controller.activeProfile, AssistiveProfile.navigation);

      // Idle: Switch 3 tap re-pulses active nav cue
      await controller.simulateNavCue(NavDirection.left, distanceMeters: 40);
      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.navSos),
      );
      expect(navEvents, [NavDirection.left, NavDirection.left]);

      // Speaking: Switch 2 tap stops audio immediately
      final describeFuture = controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.action),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.isAudioSpeaking, isTrue);
      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.mode),
      );
      await describeFuture;
      expect(stoppedSpeech, isTrue);
      expect(controller.isAudioSpeaking, isFalse);

      // Incoming Call: Switch 1 answers, then Switch 3 mutes, then Switch 2 ends
      controller.simulateIncomingCall(caller: 'Caregiver');
      expect(controller.callStatus, CallStatus.ringing);

      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.action),
      );
      expect(answered, isTrue);
      expect(controller.callStatus, CallStatus.active);

      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.navSos),
      );
      expect(muteCount, 1);
      expect(controller.isCallMuted, isTrue);

      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(button: HardwareSwitchButton.mode),
      );
      expect(ended, isTrue);
      expect(controller.callStatus, CallStatus.idle);

      // SOS long-press
      await controller.handleHardwareSwitchEvent(
        HardwareSwitchEvent(
          button: HardwareSwitchButton.navSos,
          action: HardwareSwitchAction.longPress,
        ),
      );
      expect(sosCount, 1);
      expect(controller.sosTriggered, isTrue);

      controller.dispose();
    });

    test('manages Caretaker Gmail sign-in, role switching, and 4-digit PIN',
        () async {
      final controller = PerceptionController(profileStorage: storage);
      await controller.ready;

      expect(await controller.signInWithCaretakerEmail('invalid-email'), isFalse);
      expect(
        await controller.signInWithCaretakerEmail('CareTaker@Gmail.com'),
        isTrue,
      );
      expect(controller.caretakerEmail, 'caretaker@gmail.com');

      await controller.assignUserProfile(
        wearerName: 'Ananya',
        assistiveProfile: AssistiveProfile.deafBlind,
        dangerThresholdCm: 45.0,
        cautionThresholdCm: 95.0,
        caregiverPhone: '+919876543210',
        geminiApiKey: 'key-abc',
        caretakerPin: '2468',
      );
      expect(controller.hasAssignedUserProfile, isTrue);
      expect(controller.wearerName, 'Ananya');

      final reloaded =
          await storage.loadProfileForCaretaker('caretaker@gmail.com');
      expect(reloaded, isNotNull);
      expect(reloaded!.wearerName, 'Ananya');
      expect(
        await storage.loadProfileForCaretaker('other@gmail.com'),
        isNull,
      );

      await controller.switchRole(UserRole.wearer);
      expect(controller.activeRole, UserRole.wearer);
      expect(controller.isSettingsLocked, isTrue);
      expect(controller.verifyCaretakerPin('0000'), isFalse);
      expect(controller.unlockSettingsWithPin('0000'), isFalse);
      expect(controller.isSettingsLocked, isTrue);

      expect(controller.unlockSettingsWithPin('2468'), isTrue);
      expect(controller.isSettingsLocked, isFalse);

      controller.dispose();
    });
  });
}
