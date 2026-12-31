import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'assign_user_setup_screen.dart';
import 'assistive_session_screen.dart';
import 'home_screen.dart';
import 'role_selection_login_screen.dart';
import 'user_location_screen.dart';

/// Caretaker control dashboard showing USB-OTG status, feature readiness,
/// haptic vibration tests, and one-tap handoff to User Accessibility Mode.
class CaretakerDashboardScreen extends StatelessWidget {
  const CaretakerDashboardScreen({super.key});

  Future<void> _signOut(
    BuildContext context,
    PerceptionController controller,
  ) async {
    await controller.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RoleSelectionLoginScreen()),
      (route) => false,
    );
  }

  Future<void> _handOffToUserMode(
    BuildContext context,
    PerceptionController controller,
  ) async {
    await controller.switchRole(UserRole.wearer);
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AssistiveSessionScreen()),
    );
  }

  void _showBackendPayloadPreview(
    BuildContext context,
    PerceptionController controller,
  ) {
    final formatted = const JsonEncoder.withIndent('  ')
        .convert(controller.exportBackendPayload());
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text(
          'Backend-Ready Sync Payload',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            formatted,
            style: const TextStyle(
              color: AppTheme.accentNeon,
              fontFamily: 'monospace',
              fontSize: 11,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final profile = controller.profile;

    final bool isUsbConnected =
        controller.connectionStatus == ConnectionStatus.connected ||
        controller.connectionStatus == ConnectionStatus.streaming;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Semantics(
                    header: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryCyan.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.primaryCyan),
                      ),
                      child: const Text(
                        'CARETAKER DASHBOARD',
                        style: TextStyle(
                          color: AppTheme.primaryCyan,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Open Developer Mode',
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const HomeScreen(),
                              ),
                            );
                          },
                          style: AppTheme.secondaryActionButtonStyle(),
                          child: const Text('DEV'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Semantics(
                        button: true,
                        label: 'Sign out of Caretaker Mode',
                        child: TextButton.icon(
                          onPressed: () => _signOut(context, controller),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Sign Out'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Assigned User Summary Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.primaryCyan.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.wearerName.isNotEmpty
                          ? profile.wearerName
                          : 'Assigned User',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Caretaker: ${profile.caretakerEmail.isNotEmpty ? profile.caretakerEmail : '—'}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'User: ${profile.userEmail.isNotEmpty ? profile.userEmail : '—'}',
                      style: const TextStyle(
                        color: AppTheme.accentNeon,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _StatusChip(
                          label: controller.isDeafBlindMode
                              ? 'DEAF-BLIND (SILENT)'
                              : 'NAVIGATION MODE',
                          color: controller.isDeafBlindMode
                              ? AppTheme.alertCaution
                              : AppTheme.primaryCyan,
                        ),
                        _StatusChip(
                          label:
                              'Danger < ${profile.dangerThresholdCm.round()} cm',
                          color: AppTheme.alertDanger,
                        ),
                        _StatusChip(
                          label:
                              'Caution < ${profile.cautionThresholdCm.round()} cm',
                          color: AppTheme.alertCaution,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Semantics(
                          button: true,
                          label: 'Edit assigned user profile',
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AssignUserSetupScreen(
                                    isEditing: true,
                                  ),
                                ),
                              );
                            },
                            style: AppTheme.secondaryActionButtonStyle(),
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            label: const Text('Edit Assigned User Setup'),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'View backend sync payload JSON',
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _showBackendPayloadPreview(context, controller),
                            style: AppTheme.secondaryActionButtonStyle(
                              borderColor: AppTheme.accentNeon,
                              foregroundColor: AppTheme.accentNeon,
                            ),
                            icon: const Icon(
                              Icons.cloud_done_rounded,
                              size: 18,
                            ),
                            label: Text(
                              profile.authProvider == AuthProviderType.google
                                  ? 'Google Auth • Sync JSON'
                                  : 'Backend Sync JSON',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // Feature Readiness
              const Text(
                'SYSTEM READINESS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              _ReadinessRow(
                icon: Icons.usb_rounded,
                title: 'ESP32-S3 USB-OTG Link',
                badge: isUsbConnected ? 'CONNECTED' : 'STANDBY',
                color: isUsbConnected
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
              ),
              const SizedBox(height: 8),
              _ReadinessRow(
                icon: Icons.map_rounded,
                title: 'Map Vibration Sync (#4)',
                badge: controller.hasMapNavAccess
                    ? 'ACTIVE'
                    : (controller.activeNavCue != null ? 'READY' : 'GRANT ->'),
                color: controller.hasMapNavAccess
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => controller.openMapNotificationSettings(),
              ),
              const SizedBox(height: 8),
              _ReadinessRow(
                icon: Icons.call_rounded,
                title: 'Phone Call Guard (#3)',
                badge: controller.hasPhonePermission
                    ? (profile.caregiverPhone.isNotEmpty
                          ? 'READY'
                          : 'ADD PHONE')
                    : 'GRANT ->',
                color: controller.hasPhonePermission
                    ? AppTheme.callAccent
                    : AppTheme.alertCaution,
                onTap: () => controller.requestPhonePermission(),
              ),
              const SizedBox(height: 8),
              _ReadinessRow(
                icon: Icons.center_focus_strong_rounded,
                title: 'Gemini Vision (#6)',
                badge: controller.hasGeminiKey
                    ? 'CONFIGURED IN DEV'
                    : 'NOT SET IN DEV',
                color: controller.hasGeminiKey
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
              ),

              const SizedBox(height: 22),

              // User Location & History Log (#29)
              const Text(
                'Wearer Location & History',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Semantics(
                button: true,
                label: 'View user location and history log',
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const UserLocationScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (controller.latestLocation?.isSosEvent ?? false)
                            ? AppTheme.alertDanger.withValues(alpha: 0.6)
                            : AppTheme.borderSubtle,
                      ),
                    ),
                    child: Row(
                      children: [
                        AppTheme.iconBadge(
                          Icons.my_location_rounded,
                          color:
                              (controller.latestLocation?.isSosEvent ?? false)
                                  ? AppTheme.alertDanger
                                  : AppTheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'View User Location & Log',
                                style: AppTheme.accessibleTitleStyle,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                controller.latestLocation != null
                                    ? '${controller.latestLocation!.coordinatesLabel} · ${controller.locationHistory.length} events'
                                    : 'Open location map link & history log',
                                style: AppTheme.captionStyle,
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppTheme.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // Vibration Test Controls
              const Text(
                'VIBRATION TEST CONTROLS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _VibTestButton(
                    label: 'Test Left',
                    onTap: () =>
                        controller.triggerTestVibration(NavDirection.left),
                  ),
                  _VibTestButton(
                    label: 'Test Center',
                    onTap: () =>
                        controller.triggerTestVibration(NavDirection.straight),
                  ),
                  _VibTestButton(
                    label: 'Test Right',
                    onTap: () =>
                        controller.triggerTestVibration(NavDirection.right),
                  ),
                  _VibTestButton(
                    label: 'Test Arrived',
                    onTap: () =>
                        controller.triggerTestVibration(NavDirection.arrived),
                  ),
                ],
              ),
              if (controller.lastVibrationPattern != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Last Pulse: ${controller.lastVibrationPattern}',
                    style: const TextStyle(
                      color: AppTheme.accentNeon,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 28),

              // One-tap handoff to locked User Accessibility Mode
              Semantics(
                button: true,
                label: 'Hand off device to User Accessibility Mode',
                child: ElevatedButton.icon(
                  onPressed: () => _handOffToUserMode(context, controller),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: AppTheme.accentNeon,
                  ),
                  icon: const Icon(Icons.lock_rounded, size: 24),
                  label: const Text('HAND OFF TO USER MODE'),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _ReadinessRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String badge;
  final Color color;
  final VoidCallback? onTap;

  const _ReadinessRow({
    required this.icon,
    required this.title,
    required this.badge,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.surfaceLight),
          ),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _StatusChip(label: badge, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _VibTestButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _VibTestButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: AppTheme.secondaryActionButtonStyle(
          borderColor: AppTheme.accentNeon,
          foregroundColor: AppTheme.accentNeon,
        ),
        icon: const Icon(Icons.vibration_rounded, size: 18),
        label: Text(label),
      ),
    );
  }
}
