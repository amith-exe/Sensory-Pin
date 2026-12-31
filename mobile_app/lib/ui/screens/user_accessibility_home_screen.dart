import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'assistive_session_screen.dart';
import 'caretaker_override_sheet.dart';
import 'home_screen.dart';

/// Simplified, high-contrast home screen for the wearer.
/// Temporary Caretaker Override is guarded by a 3-second hold and PIN.
class UserAccessibilityHomeScreen extends StatefulWidget {
  const UserAccessibilityHomeScreen({super.key});

  @override
  State<UserAccessibilityHomeScreen> createState() =>
      _UserAccessibilityHomeScreenState();
}

class _UserAccessibilityHomeScreenState
    extends State<UserAccessibilityHomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _holdController;
  bool _pinDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _holdController =
        AnimationController(vsync: this, duration: const Duration(seconds: 3))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed &&
                !_pinDialogOpen &&
                mounted) {
              _holdController.reset();
              _openCaretakerPinDialog();
            }
          });
  }

  @override
  void dispose() {
    _holdController.dispose();
    super.dispose();
  }

  void _startHold() {
    if (_pinDialogOpen) return;
    HapticFeedback.selectionClick();
    _holdController.forward(from: 0.0);
  }

  void _cancelHold() {
    if (_holdController.isAnimating && !_pinDialogOpen) {
      _holdController.stop();
      _holdController.value = 0.0;
    }
  }

  Future<void> _openCaretakerPinDialog() async {
    _pinDialogOpen = true;
    final controller = context.read<PerceptionController>();

    final unlocked = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _CaretakerPinDialog(controller: controller),
    );

    _pinDialogOpen = false;

    if (unlocked == true && mounted) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        backgroundColor: AppTheme.surface,
        builder: (_) => CaretakerOverrideSheet(controller: controller),
      );
      if (mounted) controller.lockSettings();
    }
  }

  void _onStartSessionPressed(
    BuildContext context,
    PerceptionController controller,
  ) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AssistiveSessionScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final profile = controller.profile;

    final bool isPinConnected =
        controller.connectionStatus == ConnectionStatus.connected ||
        controller.connectionStatus == ConnectionStatus.streaming;
    final Color connectionColor = isPinConnected
        ? AppTheme.alertSafe
        : AppTheme.alertCaution;
    final Color modeColor = controller.isDeafBlindMode
        ? AppTheme.alertCaution
        : AppTheme.primaryCyan;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: Brand + DEV toggle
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
                        color: modeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: modeColor),
                      ),
                      child: const Text(
                        'SENSORY-PIN',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Open Developer Mode',
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const HomeScreen()),
                        );
                      },
                      style: AppTheme.secondaryActionButtonStyle(),
                      child: const Text('DEV'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // Greeting
              Text(
                profile.wearerName.isNotEmpty
                    ? 'Hello, ${profile.wearerName}'
                    : 'User Mode',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (profile.caretakerEmail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  profile.caretakerEmail,
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],

              const SizedBox(height: 22),

              // High-contrast Pin Connection Card
              Semantics(
                liveRegion: true,
                label: isPinConnected
                    ? 'Sensory Pin connected'
                    : 'Sensory Pin disconnected',
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: connectionColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: connectionColor, width: 2),
                  ),
                  child: Row(
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey(isPinConnected),
                        tween: Tween<double>(
                          begin: MediaQuery.disableAnimationsOf(context)
                              ? 1
                              : 0.96,
                          end: 1,
                        ),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Icon(
                          isPinConnected
                              ? Icons.usb_rounded
                              : Icons.usb_off_rounded,
                          color: connectionColor,
                          size: 38,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPinConnected
                                  ? 'PIN CONNECTED'
                                  : 'PIN DISCONNECTED',
                              style: TextStyle(
                                color: connectionColor,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isPinConnected
                                  ? 'ESP32-S3 stream active'
                                  : 'Connect USB-C OTG cable to start hardware',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Assigned Mode Card
              Semantics(
                liveRegion: true,
                label: controller.isDeafBlindMode
                    ? 'Assigned mode: Deaf-Blind Mode, 100 percent silent haptics'
                    : 'Assigned mode: Navigation Mode',
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: modeColor, width: 1.8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        controller.isDeafBlindMode
                            ? Icons.vibration_rounded
                            : Icons.explore_rounded,
                        color: modeColor,
                        size: 34,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ASSIGNED MODE',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              controller.isDeafBlindMode
                                  ? 'DEAF-BLIND MODE'
                                  : 'NAVIGATION MODE',
                              style: TextStyle(
                                color: modeColor,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              controller.isDeafBlindMode
                                  ? '100% Silent Haptics — zero spoken audio'
                                  : profile.ttsEnabled
                                  ? 'Vibration + optional spoken voice guidance'
                                  : 'Vibration feedback only',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Primary Assistive Action (68dp)
              Semantics(
                button: true,
                label: 'Start assistive session',
                child: ElevatedButton.icon(
                  onPressed: () => _onStartSessionPressed(context, controller),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: modeColor,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: const Text('START ASSISTIVE SESSION'),
                ),
              ),

              const SizedBox(height: 12),

              // On-demand Gemini Room Describe CTA (68dp)
              Semantics(
                button: true,
                label: 'Describe room using Gemini AI',
                child: ElevatedButton.icon(
                  onPressed: controller.geminiState.isLoading
                      ? null
                      : () => controller.describeCurrentScene(),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: AppTheme.surfaceLight,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppTheme.primaryCyan,
                    size: 24,
                  ),
                  label: Text(
                    controller.geminiState.isLoading
                        ? 'DESCRIBING ROOM...'
                        : 'DESCRIBE ROOM',
                  ),
                ),
              ),

              if (controller.geminiState.lastDescription != null ||
                  controller.geminiState.error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: controller.geminiState.error != null
                            ? AppTheme.alertDanger
                            : AppTheme.primaryCyan,
                      ),
                    ),
                    child: Text(
                      controller.geminiState.error ??
                          controller.geminiState.lastDescription!,
                      style: TextStyle(
                        color: controller.geminiState.error != null
                            ? AppTheme.alertDanger
                            : Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 30),

              // Temporary Caretaker Override hold guard
              Semantics(
                button: true,
                label: 'Hold for 3 seconds to open Caretaker Override with PIN',
                child: GestureDetector(
                  onTapDown: (_) => _startHold(),
                  onTapUp: (_) => _cancelHold(),
                  onTapCancel: _cancelHold,
                  child: AnimatedBuilder(
                    animation: _holdController,
                    builder: (context, _) {
                      final double progress = _holdController.value;
                      final int remainingSeconds = (3.0 * (1.0 - progress))
                          .ceil()
                          .clamp(0, 3);

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: progress > 0
                                ? AppTheme.alertCaution
                                : AppTheme.surfaceLight,
                            width: progress > 0 ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  color: progress > 0
                                      ? AppTheme.alertCaution
                                      : Colors.white70,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    progress > 0
                                        ? 'Keep Holding (${remainingSeconds}s)...'
                                        : 'Hold 3s for Caretaker Override',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: progress > 0
                                          ? AppTheme.alertCaution
                                          : Colors.white70,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  AppTheme.alertCaution,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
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

class _CaretakerPinDialog extends StatefulWidget {
  final PerceptionController controller;

  const _CaretakerPinDialog({required this.controller});

  @override
  State<_CaretakerPinDialog> createState() => _CaretakerPinDialogState();
}

class _CaretakerPinDialogState extends State<_CaretakerPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _errorMessage;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppTheme.alertCaution, width: 1.5),
      ),
      title: const Row(
        children: [
          Icon(Icons.lock_open_rounded, color: AppTheme.alertCaution),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Caretaker PIN Required',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Enter the 4-digit Caretaker PIN for temporary settings access.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Semantics(
            textField: true,
            label: '4-digit Caretaker PIN',
            child: TextField(
              controller: _pinController,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: 10,
              ),
              decoration: InputDecoration(
                hintText: '••••',
                hintStyle: const TextStyle(
                  color: Colors.white38,
                  letterSpacing: 10,
                ),
                filled: true,
                fillColor: AppTheme.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppTheme.surfaceLight),
                ),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                _errorMessage!,
                style: const TextStyle(
                  color: AppTheme.alertDanger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
        ),
        ElevatedButton(
          onPressed: () {
            final ok = widget.controller.unlockSettingsWithPin(
              _pinController.text,
            );
            if (ok) {
              Navigator.of(context).pop(true);
            } else {
              setState(() {
                _errorMessage = 'Incorrect Caretaker PIN. Staying locked.';
              });
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.alertCaution,
            foregroundColor: Colors.black,
            minimumSize: const Size(96, 48),
          ),
          child: const Text(
            'UNLOCK',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
