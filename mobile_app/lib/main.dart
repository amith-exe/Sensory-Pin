import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'controllers/perception_controller.dart';
import 'models/app_config.dart';
import 'services/credentials_service.dart';
import 'services/profile_settings_service.dart';
import 'ui/screens/caretaker_dashboard_screen.dart';
import 'ui/screens/role_selection_login_screen.dart';
import 'ui/screens/user_accessibility_home_screen.dart';
import 'ui/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const SensoryPinApp());
}

class SensoryPinApp extends StatelessWidget {
  const SensoryPinApp({super.key});

  static const String appVersion = 'v1.0.0-alpha';

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => CredentialsService()..load(),
        ),
        ChangeNotifierProxyProvider<CredentialsService, ProfileSettingsService>(
          create: (_) => ProfileSettingsService()..load(),
          update: (_, credentials, settings) {
            final svc = settings ?? (ProfileSettingsService()..load());
            svc.attachCredentials(credentials);
            return svc;
          },
        ),
        ChangeNotifierProxyProvider2<CredentialsService, ProfileSettingsService,
            PerceptionController>(
          create: (_) => PerceptionController(),
          update: (_, credentials, settings, controller) {
            final ctrl = controller ?? PerceptionController();
            ctrl.attachCredentials(credentials);
            ctrl.syncFromProfileSettings(settings);
            return ctrl;
          },
        ),
      ],
      child: MaterialApp(
        title: 'Sensory-Pin Mobile',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        home: const _SensoryPinBootRouter(),
      ),
    );
  }
}

/// Boots into [RoleSelectionLoginScreen] until an assigned profile is saved,
/// then resumes the active role's screen automatically.
class _SensoryPinBootRouter extends StatelessWidget {
  const _SensoryPinBootRouter();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    if (!controller.isProfileLoaded || !controller.hasAssignedUserProfile) {
      return const RoleSelectionLoginScreen();
    }

    if (controller.activeRole == UserRole.wearer) {
      return const UserAccessibilityHomeScreen();
    }
    return const CaretakerDashboardScreen();
  }
}
