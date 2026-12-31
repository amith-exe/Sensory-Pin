import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../../services/credentials_service.dart';
import '../theme/app_theme.dart';
import 'dev_api_keys_screen.dart';
import 'gemini_assistant_screen.dart';
import 'perception_hud_screen.dart';
import 'profile_settings_screen.dart';

/// Developer Mode Dashboard screen for engineers to select YOLO models,
/// video/depth sources, manage centralized API keys (#27), run Gemini Room
/// Describe (#6), test Maps haptics (#4), and inspect future-hardware USB TX
/// + Virtual 0.96" OLED output.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<PerceptionController>().refreshNavPermission();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final creds = context.watch<CredentialsService>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? Semantics(
                button: true,
                label: 'Back to User Mode',
                child: IconButton(
                  tooltip: 'Back to User Mode',
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              )
            : null,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Developer Mode'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: const Text(
                'v1.0-alpha',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'API Keys & Services',
            icon: const Icon(Icons.key_rounded, color: AppTheme.primary),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DevApiKeysScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Assistant Settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ProfileSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Hero overview card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Row(
                children: [
                  AppTheme.iconBadge(
                    Icons.sensors_rounded,
                    color: AppTheme.primary,
                    size: 46,
                    iconSize: 24,
                    radius: 12,
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assistive Perception Engine',
                          style: AppTheme.accessibleTitleStyle,
                        ),
                        SizedBox(height: 3),
                        Text(
                          'ESP32-S3 OV2640 + VL53L5CX LiDAR over USB-OTG @ 921,600 baud.',
                          style: AppTheme.captionStyle,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // Section 1: API Keys & Services (#27)
            const Text('Services & Keys', style: AppTheme.sectionHeaderStyle),
            const SizedBox(height: 10),
            InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DevApiKeysScreen()),
                );
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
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
                                'API Keys & Services',
                                style: AppTheme.accessibleTitleStyle,
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Centralized vault for Gemini, Sarvam AI, and Supabase',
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _MiniStatusPill(
                          label: creds.hasGeminiKey ? 'Gemini Ready' : 'Gemini Missing',
                          ok: creds.hasGeminiKey,
                        ),
                        _MiniStatusPill(
                          label: creds.hasSarvamKey ? 'Sarvam Ready' : 'Offline TTS',
                          ok: creds.hasSarvamKey,
                        ),
                        _MiniStatusPill(
                          label: creds.supabaseCloudEnabled && creds.hasSupabaseConfig
                              ? 'Cloud Sync On'
                              : 'Local Mock',
                          ok: creds.hasSupabaseConfig,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 22),

            // Section 2: Room Description & Visual Assistant (moved from Wearer UI #29)
            const Text(
              'Room Description & Visual AI',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            _GeminiDevCard(controller: controller),

            const SizedBox(height: 22),

            // Section 3: YOLO Model Selection
            const Text(
              'Object Detection Model',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ModelSelectionCard(
                    model: YoloModelType.yolov8n,
                    isSelected: controller.activeModel == YoloModelType.yolov8n,
                    badgeText: 'Stable',
                    badgeColor: AppTheme.alertSafe,
                    onTap: () => controller.setYoloModel(YoloModelType.yolov8n),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ModelSelectionCard(
                    model: YoloModelType.yolo26n,
                    isSelected: controller.activeModel == YoloModelType.yolo26n,
                    badgeText: 'Next-Gen',
                    badgeColor: AppTheme.primary,
                    onTap: () => controller.setYoloModel(YoloModelType.yolo26n),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 22),

            // Section 4: Input Source Toggle
            const Text(
              'Video & Depth Source',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            _SourceOptionTile(
              icon: Icons.usb_rounded,
              title: 'ESP32-S3 Stream (USB-OTG)',
              subtitle: 'OV2640 camera + VL53L5CX LiDAR via USB cable',
              isSelected: controller.inputSource == InputSource.esp32Usb,
              onTap: () => controller.setInputSource(InputSource.esp32Usb),
            ),
            const SizedBox(height: 10),
            _SourceOptionTile(
              icon: Icons.camera_alt_rounded,
              title: 'Phone Camera',
              subtitle: 'Standalone YOLO object detection testing',
              isSelected: controller.inputSource == InputSource.phoneCamera,
              onTap: () => controller.setInputSource(InputSource.phoneCamera),
            ),
            const SizedBox(height: 10),
            _SourceOptionTile(
              icon: Icons.developer_mode_rounded,
              title: 'Virtual Hardware Simulator',
              subtitle: 'Interactive distance slider, auto-walk & virtual switches',
              isSelected: controller.inputSource == InputSource.simulator,
              onTap: () => controller.setInputSource(InputSource.simulator),
            ),

            const SizedBox(height: 22),

            // Section 5: Maps Nav Haptics (DEV)
            const Text(
              'Silent Maps Navigation Haptics',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            _NavHapticsDevCard(controller: controller),

            const SizedBox(height: 22),

            // Section 6: Hardware TX & Virtual 0.96" OLED Preview
            const Text(
              'Hardware TX & Virtual OLED Preview',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 10),
            _VirtualOledPreviewCard(controller: controller),

            const SizedBox(height: 24),

            // Start Perception HUD Button
            ElevatedButton.icon(
              onPressed: () async {
                final success = await controller.startPerception();
                if (context.mounted &&
                    (success ||
                        controller.inputSource == InputSource.phoneCamera)) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (ctx) => const PerceptionHudScreen(),
                    ),
                  );
                } else if (context.mounted && controller.errorMessage != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(controller.errorMessage!),
                      backgroundColor: AppTheme.alertDanger,
                    ),
                  );
                }
              },
              style: AppTheme.primaryCtaButtonStyle(),
              icon: const Icon(Icons.play_arrow_rounded, size: 22),
              label: const Text('Start Hardware & Perception'),
            ),

            if (controller.errorMessage != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.alertDanger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.alertDanger.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppTheme.alertDanger,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        controller.errorMessage!,
                        style: const TextStyle(
                          color: AppTheme.alertDanger,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _GeminiDevCard extends StatelessWidget {
  final PerceptionController controller;
  const _GeminiDevCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final state = controller.geminiState;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: state.error != null
              ? AppTheme.alertDanger.withValues(alpha: 0.5)
              : AppTheme.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppTheme.iconBadge(
                Icons.center_focus_strong_rounded,
                color: AppTheme.accent,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Room Scene Analysis',
                      style: AppTheme.accessibleTitleStyle,
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Moved out of Wearer UI into Developer Mode (#29).',
                      style: AppTheme.captionStyle,
                    ),
                  ],
                ),
              ),
              if (state.lastDescription != null)
                TextButton(
                  onPressed: controller.repeatLastGeminiDescription,
                  child: const Text('Replay'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              state.error ??
                  state.lastDescription ??
                  'Tap Describe Room (Gemini) for a spatial summary of doors and obstacles.',
              style: TextStyle(
                color: state.error != null
                    ? AppTheme.alertDanger
                    : AppTheme.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: state.isLoading
                    ? null
                    : () => controller.describeCurrentScene(),
                icon: state.isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 17),
                label: Text(
                  state.isLoading ? 'Describing...' : 'Describe Room (Gemini)',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const GeminiAssistantScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.mic_rounded, size: 17),
                label: const Text('Open Voice Assistant (Q&A)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VirtualOledPreviewCard extends StatelessWidget {
  final PerceptionController controller;
  const _VirtualOledPreviewCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final txItems = controller.recentUsbTxCommands.take(4).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppTheme.iconBadge(
                Icons.display_settings_rounded,
                color: AppTheme.primary,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  '0.96" OLED Output Mirror',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Text('I2C 0x3C', style: AppTheme.captionStyle),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF070A0D),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              controller.lastOledStatus,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.primary,
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (txItems.isEmpty)
            const Text(
              'No USB TX commands logged yet.',
              style: AppTheme.captionStyle,
            )
          else
            ...txItems.map(
              (cmd) => Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '→ $cmd',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontFamily: 'monospace',
                    fontSize: 11,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniStatusPill extends StatelessWidget {
  final String label;
  final bool ok;
  const _MiniStatusPill({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppTheme.alertSafe : AppTheme.alertCaution;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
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

class _ModelSelectionCard extends StatelessWidget {
  final YoloModelType model;
  final bool isSelected;
  final String badgeText;
  final Color badgeColor;
  final VoidCallback onTap;

  const _ModelSelectionCard({
    required this.model,
    required this.isSelected,
    required this.badgeText,
    required this.badgeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primary.withValues(alpha: 0.08)
              : AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.borderSubtle,
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected ? AppTheme.primary : AppTheme.textMuted,
                  size: 19,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              model.name,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(model.description, style: AppTheme.captionStyle),
          ],
        ),
      ),
    );
  }
}

class _SourceOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _SourceOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primary.withValues(alpha: 0.08)
              : AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.borderSubtle,
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            AppTheme.iconBadge(
              icon,
              color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
              size: 40,
              iconSize: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTheme.captionStyle),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected ? AppTheme.primary : AppTheme.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _NavHapticsDevCard extends StatelessWidget {
  final PerceptionController controller;
  const _NavHapticsDevCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final granted = controller.hasNavNotificationAccess;
    final cue = controller.latestNavCue;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppTheme.iconBadge(
                Icons.directions_walk_rounded,
                color: AppTheme.primary,
                size: 38,
                iconSize: 19,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Background Maps Cue Listener',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Muted Maps notifications → directional haptics',
                      style: AppTheme.captionStyle,
                    ),
                  ],
                ),
              ),
              Switch(
                value: controller.navCueEnabled,
                onChanged: (_) => controller.toggleNavCues(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => controller.openNavPermissionSettings(),
                  icon: Icon(
                    granted
                        ? Icons.verified_user_rounded
                        : Icons.notifications_active_rounded,
                    size: 16,
                    color: granted ? AppTheme.alertSafe : AppTheme.alertCaution,
                  ),
                  label: Text(
                    granted ? 'Access Granted' : 'Grant Notification Access',
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          granted ? AppTheme.alertSafe : AppTheme.alertCaution,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(
                  controller.esp32NavTxEnabled ? 'USB TX On' : 'USB TX Off',
                ),
                selected: controller.esp32NavTxEnabled,
                onSelected: (_) => controller.toggleEsp32NavTx(),
              ),
            ],
          ),
          if (cue != null) ...[
            const SizedBox(height: 8),
            Text(
              'Last Cue: [${cue.direction.code}] ${cue.displayInstruction}'
              '${cue.distanceText.isNotEmpty ? ' (${cue.distanceText})' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
