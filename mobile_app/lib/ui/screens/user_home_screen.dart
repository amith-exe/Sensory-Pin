import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'profile_settings_screen.dart';

/// Default end-user assistive dashboard for Sensory-Pin.
/// Keeps engineering controls isolated behind the `DEV` toggle ([HomeScreen]).
class UserHomeScreen extends StatelessWidget {
  const UserHomeScreen({super.key});

  void _openProfileSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ProfileSettingsScreen(),
      ),
    );
  }

  void _openDeveloperMode(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const HomeScreen(),
      ),
    );
  }

  void _onStartSessionPressed(
    BuildContext context,
    PerceptionController controller,
  ) {
    final profileName = controller.isDeafBlindMode
        ? 'Deaf-Blind Mode (Silent Haptics)'
        : 'Navigation Mode';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          child: Text(
            'Active Assistive Session UI ($profileName) will launch here in Step 3.',
          ),
        ),
        backgroundColor: AppTheme.surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final profile = controller.profile;

    final ({String label, Color color}) usbPill = switch (controller) {
      final c
          when c.inputSource == InputSource.esp32Usb &&
              (c.connectionStatus == ConnectionStatus.streaming ||
                  c.connectionStatus == ConnectionStatus.connected) =>
        (label: 'USB: READY', color: AppTheme.alertSafe),
      final c when c.inputSource == InputSource.phoneCamera => (
          label: 'PHONE CAM',
          color: AppTheme.primaryCyan,
        ),
      _ => (label: 'USB: STANDBY', color: AppTheme.alertCaution),
    };

    final bool hasGeminiKey = profile.geminiApiKey.trim().isNotEmpty;
    final bool isUsbReady =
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
              // Top bar: Brand + USB Status + DEV toggle + Settings gear
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        header: true,
                        label: 'Sensory-Pin Assistive Home',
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
                            'SENSORY-PIN',
                            style: TextStyle(
                              color: AppTheme.primaryCyan,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        liveRegion: true,
                        label: 'Connection status: ${usbPill.label}',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: usbPill.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: usbPill.color.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Text(
                            usbPill.label,
                            style: TextStyle(
                              color: usbPill.color,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Open Developer Mode',
                        child: OutlinedButton(
                          onPressed: () => _openDeveloperMode(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryCyan,
                            minimumSize: const Size(
                              AppTheme.minTouchTargetSize,
                              AppTheme.minTouchTargetSize,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            side: const BorderSide(
                              color: AppTheme.primaryCyan,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'DEV',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Semantics(
                        button: true,
                        label: 'Open Profile and Preferences Settings',
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: AppTheme.minTouchTargetSize,
                            minHeight: AppTheme.minTouchTargetSize,
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(
                                color: AppTheme.surfaceLight,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.settings_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () => _openProfileSettings(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              if (!profile.hasCompletedSetup) ...[
                const SizedBox(height: 16),
                Semantics(
                  button: true,
                  label: 'Complete Profile Setup',
                  child: Material(
                    color: AppTheme.primaryCyan.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _openProfileSettings(context),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppTheme.primaryCyan.withValues(alpha: 0.5),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              color: AppTheme.primaryCyan,
                              size: 22,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Complete Profile Setup — configure thresholds, caregiver phone & Gemini key',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            SizedBox(width: 8),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: AppTheme.primaryCyan,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // Section 1: Active Assistive Profile
              const Text(
                'ACTIVE ASSISTIVE PROFILE',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ProfileModeCard(
                      icon: Icons.explore_rounded,
                      title: 'Navigation Mode',
                      subtitle: 'Vibration + Opt TTS',
                      isSelected: !controller.isDeafBlindMode,
                      accentColor: AppTheme.primaryCyan,
                      onTap: () => controller.setAssistiveProfile(
                        AssistiveProfile.navigation,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ProfileModeCard(
                      icon: Icons.vibration_rounded,
                      title: 'Deaf-Blind Mode',
                      subtitle: '100% Silent Haptics',
                      isSelected: controller.isDeafBlindMode,
                      accentColor: AppTheme.alertCaution,
                      onTap: () => controller.setAssistiveProfile(
                        AssistiveProfile.deafBlind,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(
                  controller.isDeafBlindMode
                      ? 'Active: Deaf-Blind Mode — all spoken TTS audio is disabled.'
                      : profile.ttsEnabled
                          ? 'Active: Navigation Mode — vibration + optional spoken TTS ready.'
                          : 'Active: Navigation Mode — vibration only (TTS turned off in settings).',
                  style: TextStyle(
                    color: controller.isDeafBlindMode
                        ? AppTheme.alertCaution
                        : Colors.white60,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Section 2: System Readiness
              const Text(
                'SYSTEM READINESS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 12),

              _ReadinessCard(
                icon: Icons.usb_rounded,
                title: 'ESP32-S3 USB-OTG Link',
                subtitle: isUsbReady
                    ? 'Streaming hardware telemetry over USB-C OTG'
                    : 'Tap to inspect or connect via USB-C OTG cable',
                badgeLabel: isUsbReady ? 'Connected' : 'Not Connected',
                badgeColor:
                    isUsbReady ? AppTheme.alertSafe : AppTheme.alertCaution,
                onTap: () => _openDeveloperMode(context),
              ),
              const SizedBox(height: 10),
              _ReadinessCard(
                icon: Icons.map_rounded,
                title: 'Map Vibration Sync (#4)',
                subtitle: 'Converts Google Maps turns to L/C/R pulses',
                badgeLabel: controller.activeNavCue != null
                    ? 'Active'
                    : 'Needs Access ->',
                badgeColor: controller.activeNavCue != null
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => _openProfileSettings(context),
              ),
              const SizedBox(height: 10),
              _ReadinessCard(
                icon: Icons.call_rounded,
                title: 'Phone Call Guard (#3)',
                subtitle: 'Alerts on ring; answer via pin switches',
                badgeLabel: switch (controller.callStatus) {
                  CallStatus.ringing => 'Ringing',
                  CallStatus.active => 'In Call',
                  CallStatus.idle => 'Ready',
                },
                badgeColor: controller.callStatus == CallStatus.idle
                    ? AppTheme.alertSafe
                    : AppTheme.callAccent,
                onTap: () => _openProfileSettings(context),
              ),
              const SizedBox(height: 10),
              _ReadinessCard(
                icon: Icons.auto_awesome_rounded,
                title: 'Gemini Room AI (#6)',
                subtitle: 'On-demand room & doorway spatial summary',
                badgeLabel: hasGeminiKey ? 'Key Set' : 'Set Key ->',
                badgeColor:
                    hasGeminiKey ? AppTheme.alertSafe : AppTheme.alertCaution,
                onTap: () => _openProfileSettings(context),
              ),

              const SizedBox(height: 28),

              // Primary Start Assistive Session CTA (68dp height)
              Semantics(
                button: true,
                label: 'Start assistive session',
                child: ElevatedButton.icon(
                  onPressed: () => _onStartSessionPressed(context, controller),
                  style: AppTheme.primaryCtaButtonStyle(),
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: const Text('START ASSISTIVE SESSION'),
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

class _ProfileModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  const _ProfileModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '$title, $subtitle',
      child: Material(
        color: isSelected ? AppTheme.surfaceLight : AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? accentColor : Colors.white12,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      icon,
                      color: isSelected ? accentColor : Colors.white60,
                      size: 26,
                    ),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected ? accentColor : Colors.white30,
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: isSelected ? accentColor : Colors.white60,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final Color badgeColor;
  final VoidCallback onTap;

  const _ReadinessCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.badgeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. Status: $badgeLabel. $subtitle',
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.surfaceLight),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: badgeColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: badgeColor.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
