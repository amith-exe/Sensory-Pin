import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sensory_pin_app/controllers/perception_controller.dart';
import 'package:sensory_pin_app/main.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/services/credentials_service.dart';
import 'package:sensory_pin_app/services/location_log_repository.dart';
import 'package:sensory_pin_app/services/pin_hash_helper.dart';
import 'package:sensory_pin_app/services/profile_storage_service.dart';
import 'package:sensory_pin_app/ui/screens/assign_user_setup_screen.dart';
import 'package:sensory_pin_app/ui/screens/assistive_session_screen.dart';
import 'package:sensory_pin_app/ui/screens/caretaker_dashboard_screen.dart';
import 'package:sensory_pin_app/ui/screens/caretaker_override_sheet.dart';
import 'package:sensory_pin_app/ui/screens/dev_api_keys_screen.dart';
import 'package:sensory_pin_app/ui/screens/perception_hud_screen.dart';
import 'package:sensory_pin_app/ui/screens/role_selection_login_screen.dart';
import 'package:sensory_pin_app/ui/screens/user_accessibility_home_screen.dart';
import 'package:sensory_pin_app/ui/screens/user_location_screen.dart';
import 'package:sensory_pin_app/ui/theme/app_theme.dart';
import 'package:sensory_pin_app/ui/widgets/virtual_switch_bar.dart';

class _InMemoryCredentialsStore implements SecureKeyValueStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _InMemoryProfileStorage extends ProfileStorageService {
  UserProfileConfig _saved = const UserProfileConfig();

  @override
  Future<UserProfileConfig> loadProfile() async => _saved;

  @override
  Future<bool> saveProfile(UserProfileConfig config) async {
    _saved = config;
    return true;
  }

  @override
  Future<UserProfileConfig?> loadProfileForCaretaker(
    String caretakerEmail,
  ) async {
    if (_saved.caretakerEmail.trim().toLowerCase() ==
            caretakerEmail.trim().toLowerCase() &&
        _saved.isProfileAssigned) {
      return _saved;
    }
    return null;
  }

  @override
  Future<void> clearProfile() async {
    _saved = const UserProfileConfig();
  }
}

void main() {
  testWidgets(
    'SensoryPinApp boots to minimal two-icon RoleSelectionLoginScreen',
    (WidgetTester tester) async {
      await tester.pumpWidget(const SensoryPinApp());
      await tester.pumpAndSettle();

      expect(find.text('SENSORY-PIN'), findsOneWidget);
      expect(find.text('Caretaker Mode'), findsOneWidget);
      expect(find.text('User Mode'), findsOneWidget);
      expect(find.text('DEV'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets('User Mode links seeded user@gmail.com directly without errors', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const RoleSelectionLoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('User Mode'));
    await tester.pumpAndSettle();

    expect(find.text('USER MODE'), findsOneWidget);
    expect(find.text('OPEN USER MODE'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'user@gmail.com');
    await tester.tap(find.text('OPEN USER MODE'));
    await tester.pumpAndSettle();

    expect(find.text('Hello, Ananya'), findsOneWidget);
    expect(find.text('caretaker@gmail.com'), findsOneWidget);
    expect(find.text('NAVIGATION MODE'), findsOneWidget);
  });

  testWidgets('Caretaker setup does not request a Gemini API key', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const AssignUserSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Set Up Wearer Profile'), findsOneWidget);
    expect(find.textContaining('Gemini API Key'), findsNothing);
    expect(find.text('Test Gemini'), findsNothing);
  });

  testWidgets('Hard of Hearing setup shows visual and vibration options only', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const AssignUserSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Caretaker Email'),
      'c@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'User Email'),
      'u@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, "User's Name"),
      'User',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hard of Hearing / Deaf'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Visual Alerts'), findsOneWidget);
    expect(find.text('Vibration Alerts'), findsOneWidget);
    expect(find.text('Alert Distance'), findsNothing);
    expect(find.text('Spoken Voice Guidance'), findsNothing);
    expect(find.text('Speech Speed'), findsNothing);
  });

  testWidgets('DEV toggle opens Developer Mode and returns to Role Selection', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SensoryPinApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('DEV'));
    await tester.pumpAndSettle();

    expect(find.text('Developer Mode'), findsOneWidget);
    expect(find.text('API Keys & Services'), findsOneWidget);
    expect(find.text('Describe Room (Gemini)'), findsOneWidget);
    expect(find.text('0.96" OLED Output Mirror'), findsOneWidget);
    expect(find.text('YOLOv8 Nano'), findsOneWidget);
    expect(find.text('YOLO26 Nano'), findsOneWidget);
    expect(find.text('Silent Maps Navigation Haptics'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to User Mode'));
    await tester.pumpAndSettle();

    expect(find.text('Caretaker Mode'), findsOneWidget);
  });

  testWidgets(
    'Developer Nav Haptics Lab triggers directional cues and HUD banner',
    (WidgetTester tester) async {
      late PerceptionController controller;
      await tester.runAsync(() async {
        controller = PerceptionController(
          profileStorage: _InMemoryProfileStorage(),
        );
        await controller.ready;
        await controller.setInputSource(InputSource.simulator);
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<PerceptionController>.value(
          value: controller,
          child: const MaterialApp(home: PerceptionHudScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Hardware Test Suite'), findsOneWidget);
      await tester.tap(find.text('Hardware Test Suite'));
      await tester.pump();

      expect(find.text('Nav Haptics Lab'), findsOneWidget);

      await tester.ensureVisible(find.text('Right'));
      await tester.tap(find.text('Right'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.latestNavCue?.direction, NavDirection.right);
      expect(find.text('NAV:R [NO-USB]'), findsOneWidget);

      await tester.ensureVisible(find.text('Turn left (35 m)'));
      await tester.tap(find.text('Turn left (35 m)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('NAV:L [NO-USB]'), findsOneWidget);
      expect(find.text('Turn left onto MG Road'), findsOneWidget);
      expect(find.text('35 m'), findsOneWidget);
    },
  );

  testWidgets('AssignUserSetupScreen enforces Deaf-Blind zero-audio notice', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const AssignUserSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Caretaker Email'),
      'caregiver@gmail.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'User Email'),
      'wearer@gmail.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, "User's Name"),
      'Wearer',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deaf-Blind'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Zero-Audio Guarantee'), findsOneWidget);
    expect(
      find.textContaining('voice and speech controls are disabled'),
      findsOneWidget,
    );
  });

  testWidgets('AssignUserSetupScreen persists the assigned wearer profile', (
    WidgetTester tester,
  ) async {
    final storage = _InMemoryProfileStorage();
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(profileStorage: storage);
      await controller.ready;
      await controller.signInWithCaretakerEmail('caretaker@gmail.com');
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const AssignUserSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Caretaker Email'),
      'caretaker@gmail.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'User Email'),
      'ananya@gmail.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, "User's Name"),
      'Ananya',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deaf-Blind'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Emergency Contact Number'),
      '+919876543210',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '4-Digit Settings Lock PIN'),
      '1234',
    );
    await tester.tap(find.text('Wide'));
    final saveFinder = find.text('Save & Finish Setup');
    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(find.text('CARETAKER DASHBOARD'), findsOneWidget);
    final reloaded = await storage.loadProfileForCaretaker(
      ' CARETAKER@GMAIL.COM ',
    );
    expect(reloaded, isNotNull);
    expect(reloaded!.wearerName, 'Ananya');
    expect(reloaded.userEmail, 'ananya@gmail.com');
    expect(reloaded.activeProfile, AssistiveProfile.deafBlind);
    expect(reloaded.disabilityType, DisabilityType.deafBlind);
    expect(reloaded.alertPreset, AlertPreset.wide);
    expect(PinHashHelper.isHashed(reloaded.caretakerPin), isTrue);
    expect(PinHashHelper.verifyPin('1234', reloaded.caretakerPin), isTrue);
    expect(reloaded.hasCompletedSetup, isTrue);

    final signOut = find.text('Sign Out');
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    expect(find.text('Caretaker Mode'), findsOneWidget);
    expect(controller.hasAssignedUserProfile, isFalse);
    expect(await controller.signInWithUserEmail('user@gmail.com'), isTrue);
    expect(controller.wearerName, 'Ananya');
  });

  testWidgets(
    'UserAccessibilityHomeScreen guards settings with 3s hold + PIN',
    (WidgetTester tester) async {
      late PerceptionController controller;
      await tester.runAsync(() async {
        controller = PerceptionController(
          profileStorage: _InMemoryProfileStorage(),
        );
        await controller.ready;
        await controller.assignUserProfile(
          wearerName: 'Ananya',
          assistiveProfile: AssistiveProfile.deafBlind,
          dangerThresholdCm: 50.0,
          cautionThresholdCm: 100.0,
          caregiverPhone: '+919876543210',
          geminiApiKey: 'demo-key',
          caretakerPin: '1234',
          caretakerEmail: 'care@gmail.com',
        );
        await controller.switchRole(UserRole.wearer);
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const UserAccessibilityHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, Ananya'), findsOneWidget);
      expect(find.text('PIN DISCONNECTED'), findsOneWidget);
      expect(find.text('DEAF-BLIND MODE'), findsOneWidget);
      expect(find.text('Hold 3s for Caretaker Override'), findsOneWidget);

      final guardFinder = find.text('Hold 3s for Caretaker Override');
      await tester.ensureVisible(guardFinder);
      final gesture = await tester.startGesture(tester.getCenter(guardFinder));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Caretaker PIN Required'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '9999');
      await tester.tap(find.text('UNLOCK'));
      await tester.pumpAndSettle();
      expect(
        find.text('Incorrect Caretaker PIN. Staying locked.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('UNLOCK'));
      await tester.pumpAndSettle();
      expect(find.text('Caretaker Override'), findsOneWidget);
      expect(find.text('Done & Return to User Mode'), findsOneWidget);
      expect(controller.activeRole, UserRole.wearer);
      await tester.tap(find.text('Done & Return to User Mode'));
      await tester.pumpAndSettle();
      expect(controller.activeRole, UserRole.wearer);
      expect(controller.isSettingsLocked, isTrue);
      expect(find.text('Hello, Ananya'), findsOneWidget);
      expect(find.text('DEAF-BLIND MODE'), findsOneWidget);
    },
  );

  testWidgets('Caretaker override logout preserves seeded local links', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
      await controller.signInWithUserEmail('user@gmail.com');
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: CaretakerOverrideSheet(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logout / Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Caretaker Mode'), findsOneWidget);
    expect(controller.hasAssignedUserProfile, isFalse);
    expect(await controller.signInWithUserEmail('user@gmail.com'), isTrue);
    expect(controller.wearerName, 'Ananya');
  });

  testWidgets(
    'AssistiveSessionScreen handles Obstacle, Call, Maps, Gemini, SOS & Deaf-Blind silence',
    (WidgetTester tester) async {
      final spokenTexts = <String>[];
      late PerceptionController controller;
      await tester.runAsync(() async {
        controller = PerceptionController(
          profileStorage: _InMemoryProfileStorage(),
          onGeminiDescribeHook: (bytes, distMm) async =>
              'Doorway ahead, chair on right.',
          onSpeakHook: (text, rate) async => spokenTexts.add(text),
        );
        await controller.ready;
        await controller.assignUserProfile(
          wearerName: 'Ananya',
          assistiveProfile: AssistiveProfile.deafBlind,
          dangerThresholdCm: 50.0,
          cautionThresholdCm: 100.0,
          caregiverPhone: '+919876543210',
          geminiApiKey: 'demo-key',
          caretakerPin: '1234',
          caretakerEmail: 'care@gmail.com',
        );
        await controller.switchRole(UserRole.wearer);
      });
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const AssistiveSessionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.setSimulatedDistanceCm(35.0);
      await tester.pumpAndSettle();
      expect(find.text('DANGER OBSTACLE'), findsOneWidget);
      expect(find.text('35.0 cm'), findsOneWidget);

      await controller.simulateNavCue(NavDirection.left, distanceMeters: 30);
      await tester.pumpAndSettle();
      expect(find.text('Turn left in 30 m'), findsOneWidget);

      controller.simulateIncomingCall(caller: 'Caregiver');
      await tester.pumpAndSettle();
      expect(find.text('INCOMING CALL'), findsOneWidget);
      await tester.tap(find.text('ANSWER CALL'));
      await tester.pumpAndSettle();
      expect(find.text('ACTIVE CALL'), findsOneWidget);
      await tester.tap(find.text('END CALL'));
      await tester.pumpAndSettle();
      expect(find.text('ACTIVE CALL'), findsNothing);

      // Describe Room & Ask Gemini moved out of Wearer UI into DEV Mode (#29)
      expect(find.text('DESCRIBE ROOM (GEMINI AI)'), findsNothing);
      expect(find.text('ASK GEMINI (VOICE Q&A)'), findsNothing);

      // Underlying controller hook still works for future hardware switches (#11)
      await controller.describeCurrentScene();
      await tester.pumpAndSettle();
      expect(controller.geminiState.lastDescription, 'Doorway ahead, chair on right.');
      expect(spokenTexts, isEmpty);

      final sosFinder = find.text('CARETAKER SOS (+919876543210)');
      await tester.ensureVisible(sosFinder);
      await tester.tap(sosFinder);
      await tester.pumpAndSettle();
      expect(find.text('SOS ALERT TRIGGERED'), findsOneWidget);
    },
  );

  testWidgets('VirtualSwitchBar dispatches switches, map cues, and call sim', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Consumer<PerceptionController>(
              builder: (_, c, _) => VirtualSwitchBar(controller: c),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('BTN2: Mode'));
    await tester.pumpAndSettle();
    expect(controller.activeProfile, AssistiveProfile.deafBlind);

    await tester.tap(find.text('L'));
    await tester.pumpAndSettle();
    expect(controller.activeNavCue?.direction, NavDirection.left);

    await tester.tap(find.text('Sim Call'));
    await tester.pumpAndSettle();
    expect(controller.callStatus, CallStatus.ringing);
    expect(find.text('End Call'), findsOneWidget);
  });

  testWidgets('DevApiKeysScreen renders cards and blocks service_role keys', (
    WidgetTester tester,
  ) async {
    final creds = CredentialsService(store: _InMemoryCredentialsStore());
    await creds.load();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: creds,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const DevApiKeysScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Encrypted Device Vault'), findsOneWidget);
    expect(find.text('Gemini Vision'), findsOneWidget);
    expect(find.text('Sarvam AI Voice'), findsOneWidget);
    expect(find.text('Supabase Backend'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Project URL'),
      'https://demo.supabase.co',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Public Anon Key (Never service_role)'),
      'sb_secret_forbidden',
    );
    final saveBtn = find.text('Save All Credentials');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Refused: never enter a Supabase service_role'),
      findsOneWidget,
    );
    expect(creds.hasSupabaseConfig, isFalse);
  });

  testWidgets('CaretakerDashboardScreen opens UserLocationScreen with filters', (
    WidgetTester tester,
  ) async {
    late PerceptionController controller;
    await tester.runAsync(() async {
      controller = PerceptionController(
        profileStorage: _InMemoryProfileStorage(),
        locationRepository: MockLocationLogRepository(inMemoryOnly: true),
      );
      await controller.ready;
    });
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const CaretakerDashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final locBtn = find.text('View User Location & Log');
    await tester.ensureVisible(locBtn);
    await tester.tap(locBtn);
    await tester.pumpAndSettle();

    expect(find.byType(UserLocationScreen), findsOneWidget);
    expect(find.text('Latest Known Position'), findsOneWidget);
    expect(find.text('SOS Alert'), findsOneWidget);

    await tester.tap(find.text('SOS'));
    await tester.pumpAndSettle();
    expect(find.text('1 entries'), findsOneWidget);

    await tester.tap(find.text('Pin Events'));
    await tester.pumpAndSettle();
    expect(find.text('2 entries'), findsOneWidget);
  });
}
