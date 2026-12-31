import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/credentials_service.dart';
import '../../services/profile_settings_service.dart';
import '../theme/app_theme.dart';
import 'dev_api_keys_screen.dart';

/// Profile & Assistant Settings screen.
/// API key editing is unified into Developer Mode's [DevApiKeysScreen] (#27).
class ProfileSettingsScreen extends StatelessWidget {
  const ProfileSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ProfileSettingsService>();
    final creds = context.watch<CredentialsService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assistant Settings'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Read-only link to centralized DEV API Keys (#27)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppTheme.iconBadge(
                        Icons.key_rounded,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Centralized API Keys',
                              style: AppTheme.accessibleTitleStyle,
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Managed inside Developer Mode (Gemini, Sarvam, Supabase).',
                              style: AppTheme.captionStyle,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _StatusChip(
                        label: creds.hasGeminiKey
                            ? 'Gemini: Configured'
                            : 'Gemini: Not Set',
                        ok: creds.hasGeminiKey,
                      ),
                      _StatusChip(
                        label: creds.hasSarvamKey
                            ? 'Sarvam TTS: Configured'
                            : 'Sarvam TTS: Offline Fallback',
                        ok: creds.hasSarvamKey,
                      ),
                      _StatusChip(
                        label: creds.hasSupabaseConfig
                            ? 'Supabase: Configured'
                            : 'Supabase: Local Mock',
                        ok: creds.hasSupabaseConfig,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const DevApiKeysScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('Open API Keys & Services (DEV)'),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 26),
            const Text(
              'Assistant Feedback Mode',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            for (final mode in AssistantFeedbackMode.values) ...[
              _buildModeTile(settings, mode),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 22),
            const Text(
              'Inactivity Auto-Timeout',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [15, 30, 60, 0].map((seconds) {
                final selected = settings.inactivityTimeoutSeconds == seconds;
                final label = seconds == 0 ? 'Off' : '${seconds}s';
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) =>
                      settings.setInactivityTimeoutSeconds(seconds),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTile(
    ProfileSettingsService settings,
    AssistantFeedbackMode mode,
  ) {
    final selected = settings.feedbackMode == mode;
    final icon = mode == AssistantFeedbackMode.navigation
        ? Icons.volume_up_rounded
        : Icons.hearing_disabled_rounded;
    final accent =
        mode == AssistantFeedbackMode.navigation ? AppTheme.primary : AppTheme.alertCaution;

    return InkWell(
      onTap: () => settings.setFeedbackMode(mode),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.08)
              : AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : AppTheme.borderSubtle,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            AppTheme.iconBadge(
              icon,
              color: selected ? accent : AppTheme.textMuted,
              size: 38,
              iconSize: 19,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mode.title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mode.subtitle,
                    style: AppTheme.captionStyle,
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? accent : AppTheme.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool ok;

  const _StatusChip({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppTheme.alertSafe : AppTheme.alertCaution;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
