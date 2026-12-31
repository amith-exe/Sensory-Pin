import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'caretaker_override_sheet.dart';
import 'gemini_assistant_screen.dart';
import 'user_accessibility_home_screen.dart';

/// Active end-user assistive session screen.
/// Zero bounding-box/FPS clutter; oversized high-contrast cards for:
/// - Obstacle Proximity Alerts (<50cm danger, 50-100cm caution, >100cm safe)
/// - Call Priority Override (#3 in #A855F7)
/// - Silent Map Turn Vibration (#4)
/// - Gemini Room Describe (#6)
/// - Caretaker SOS & temporary 3-second Hold + PIN Override
class AssistiveSessionScreen extends StatefulWidget {
  const AssistiveSessionScreen({super.key});

  @override
  State<AssistiveSessionScreen> createState() => _AssistiveSessionScreenState();
}

class _AssistiveSessionScreenState extends State<AssistiveSessionScreen>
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
      builder: (_) => _SessionCaretakerPinDialog(controller: controller),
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

  Future<void> _stopToWearerHome(PerceptionController controller) async {
    await controller.stopPerception();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const UserAccessibilityHomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final profile = controller.profile;

    final bool isPinConnected =
        controller.connectionStatus == ConnectionStatus.connected ||
        controller.connectionStatus == ConnectionStatus.streaming;
    final Color modeColor = controller.isDeafBlindMode
        ? AppTheme.alertCaution
        : AppTheme.primaryCyan;

    final ({Color color, String title, IconData icon}) obstacleStyle =
        switch (controller.alertLevel) {
          AlertLevel.danger => (
            color: AppTheme.alertDanger,
            title: 'DANGER OBSTACLE',
            icon: Icons.warning_amber_rounded,
          ),
          AlertLevel.caution => (
            color: AppTheme.alertCaution,
            title: 'CAUTION OBSTACLE',
            icon: Icons.info_outline_rounded,
          ),
          AlertLevel.safe => (
            color: AppTheme.alertSafe,
            title: 'CLEAR PATH',
            icon: Icons.check_circle_outline_rounded,
          ),
          AlertLevel.unknown => (
            color: Colors.white54,
            title: 'STANDBY / NO LIDAR',
            icon: Icons.radar_rounded,
          ),
        };

    final String distanceText = controller.latestDistanceMm > 0
        ? '${controller.latestDistanceCm.toStringAsFixed(1)} cm'
        : '-- cm';

    final navCue = controller.activeNavCue;
    final geminiState = controller.geminiState;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Status Bar: Mode + Pin Connection
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: modeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: modeColor),
                      ),
                      child: Text(
                        controller.isDeafBlindMode
                            ? 'DEAF-BLIND MODE (SILENT)'
                            : 'NAVIGATION MODE',
                        style: TextStyle(
                          color: modeColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (isPinConnected
                                    ? AppTheme.alertSafe
                                    : AppTheme.alertCaution)
                                .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isPinConnected
                              ? AppTheme.alertSafe
                              : AppTheme.alertCaution,
                        ),
                      ),
                      child: Text(
                        isPinConnected ? 'PIN CONNECTED' : 'PIN DISCONNECTED',
                        style: TextStyle(
                          color: isPinConnected
                              ? AppTheme.alertSafe
                              : AppTheme.alertCaution,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // 1. Incoming / Active Call Priority Override Banner (#3)
              if (controller.callStatus != CallStatus.idle) ...[
                _CallOverrideBanner(controller: controller),
                const SizedBox(height: 16),
              ],

              // 2. SOS Active Banner (if triggered)
              if (controller.sosTriggered) ...[
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.alertDanger.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.alertDanger, width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'SOS ALERT TRIGGERED',
                          style: TextStyle(
                            color: AppTheme.alertDanger,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          profile.caregiverPhone.isNotEmpty
                              ? 'Emergency contact: ${profile.caregiverPhone}'
                              : 'No caregiver phone saved in profile.',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: controller.clearSosAlert,
                          style: AppTheme.secondaryActionButtonStyle(
                            borderColor: Colors.white70,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('DISMISS SOS'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // 3. Obstacle Proximity Status Banner
              Semantics(
                liveRegion: true,
                label:
                    'Obstacle status: ${obstacleStyle.title}. Distance: $distanceText',
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: obstacleStyle.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: obstacleStyle.color, width: 2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            obstacleStyle.icon,
                            color: obstacleStyle.color,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              obstacleStyle.title,
                              style: TextStyle(
                                color: obstacleStyle.color,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        distanceText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Danger < ${profile.dangerThresholdCm.round()} cm • Caution < ${profile.cautionThresholdCm.round()} cm',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 4. Silent Map Turn Vibration Banner (#4 slot)
              Semantics(
                liveRegion: true,
                label: navCue != null
                    ? 'Map navigation: ${navCue.instruction}'
                    : 'Map navigation standby',
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.surfaceLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          const Text(
                            'MAP NAVIGATION (#4)',
                            style: AppTheme.sectionHeaderStyle,
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                onPressed: () => controller
                                    .triggerTestVibration(NavDirection.left),
                                style: AppTheme.secondaryActionButtonStyle(),
                                child: const Text('Test L'),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () => controller
                                    .triggerTestVibration(NavDirection.right),
                                style: AppTheme.secondaryActionButtonStyle(),
                                child: const Text('Test R'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        navCue != null
                            ? navCue.instruction
                            : 'Waiting for Google Maps turn cue',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (controller.lastVibrationPattern != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Last pulse: ${controller.lastVibrationPattern}',
                          style: const TextStyle(
                            color: AppTheme.accentNeon,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 5. Gemini Room Description Card (#6 slot)
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: geminiState.error != null
                          ? AppTheme.alertDanger
                          : AppTheme.primaryCyan.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          const Text(
                            'GEMINI ROOM AI (#6)',
                            style: AppTheme.sectionHeaderStyle,
                          ),
                          if (geminiState.lastDescription != null)
                            OutlinedButton(
                              onPressed: controller.repeatLastGeminiDescription,
                              style: AppTheme.secondaryActionButtonStyle(),
                              child: Text(
                                controller.isDeafBlindMode
                                    ? 'Pulse Replay'
                                    : 'Replay',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        geminiState.error ?? geminiState.lastDescription ?? 'Tap Describe Room below for a spatial summary of doors and obstacles.',
                        style: TextStyle(
                          color: geminiState.error != null
                              ? AppTheme.alertDanger
                              : Colors.white,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (controller.lastSwitchEvent != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Last Pin Switch: ${controller.lastSwitchEvent!.displayLabel}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],

              const SizedBox(height: 20),

              // Primary Action 1: Describe Room (68dp)
              Semantics(
                button: true,
                label: 'Describe room using Gemini AI',
                child: ElevatedButton.icon(
                  onPressed: geminiState.isLoading
                      ? null
                      : () => controller.describeCurrentScene(),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: AppTheme.primaryCyan,
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 26),
                  label: Text(
                    geminiState.isLoading
                        ? 'DESCRIBING ROOM...'
                        : 'DESCRIBE ROOM (GEMINI AI)',
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Voice Q&A with Gemini Visual Assistant (68dp)
              Semantics(
                button: true,
                label: 'Open Gemini voice visual assistant',
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const GeminiAssistantScreen(),
                      ),
                    );
                  },
                  style: AppTheme.secondaryActionButtonStyle(
                    borderColor: AppTheme.primaryCyan,
                    foregroundColor: AppTheme.primaryCyan,
                  ).copyWith(
                    minimumSize: const WidgetStatePropertyAll(
                      Size(double.infinity, AppTheme.primaryCtaHeight),
                    ),
                  ),
                  icon: const Icon(Icons.mic_rounded, size: 26),
                  label: const Text('ASK GEMINI (VOICE Q&A)'),
                ),
              ),

              const SizedBox(height: 12),

              // Primary Action 2: Caretaker SOS (68dp)
              Semantics(
                button: true,
                label: profile.caregiverPhone.isNotEmpty
                    ? 'Trigger Caretaker SOS for ${profile.caregiverPhone}'
                    : 'Trigger Caretaker SOS',
                child: ElevatedButton.icon(
                  onPressed: () => controller.triggerSosAlert(),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: AppTheme.alertDanger,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.sos_rounded, size: 28),
                  label: Text(
                    profile.caregiverPhone.isNotEmpty
                        ? 'CARETAKER SOS (${profile.caregiverPhone})'
                        : 'CARETAKER SOS',
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Primary Action 3: Stop Session back to Wearer Home (68dp)
              Semantics(
                button: true,
                label: 'Stop assistive session',
                child: ElevatedButton.icon(
                  onPressed: () => _stopToWearerHome(controller),
                  style: AppTheme.primaryCtaButtonStyle(
                    backgroundColor: AppTheme.surfaceLight,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 26),
                  label: const Text('STOP SESSION'),
                ),
              ),

              const SizedBox(height: 22),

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

class _CallOverrideBanner extends StatelessWidget {
  final PerceptionController controller;

  const _CallOverrideBanner({required this.controller});

  @override
  Widget build(BuildContext context) {
    final bool isRinging = controller.callStatus == CallStatus.ringing;
    final String caller = controller.callerLabel ?? 'Incoming Call';

    return Semantics(
      liveRegion: true,
      label: isRinging
          ? 'Incoming call from $caller'
          : 'Active call with $caller',
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.callAccent.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.callAccent, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.call_rounded,
                  color: AppTheme.callAccent,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isRinging ? 'INCOMING CALL' : 'ACTIVE CALL',
                    style: const TextStyle(
                      color: AppTheme.callAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              caller,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            if (isRinging)
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Answer incoming call',
                      child: ElevatedButton(
                        onPressed: () => controller.answerIncomingCall(),
                        style: AppTheme.primaryCtaButtonStyle(
                          backgroundColor: AppTheme.alertSafe,
                        ),
                        child: const Text('ANSWER CALL'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Reject incoming call',
                      child: ElevatedButton(
                        onPressed: () => controller.rejectOrEndCall(),
                        style: AppTheme.primaryCtaButtonStyle(
                          backgroundColor: AppTheme.alertDanger,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('REJECT CALL'),
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: controller.isCallMuted
                          ? 'Unmute call'
                          : 'Mute call',
                      child: OutlinedButton(
                        onPressed: () => controller.toggleCallMute(),
                        style:
                            AppTheme.secondaryActionButtonStyle(
                              borderColor: AppTheme.callAccent,
                              foregroundColor: Colors.white,
                            ).copyWith(
                              minimumSize: const WidgetStatePropertyAll(
                                Size(
                                  double.infinity,
                                  AppTheme.primaryCtaHeight,
                                ),
                              ),
                            ),
                        child: Text(controller.isCallMuted ? 'UNMUTE' : 'MUTE'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'End active call',
                      child: ElevatedButton(
                        onPressed: () => controller.rejectOrEndCall(),
                        style: AppTheme.primaryCtaButtonStyle(
                          backgroundColor: AppTheme.alertDanger,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('END CALL'),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SessionCaretakerPinDialog extends StatefulWidget {
  final PerceptionController controller;

  const _SessionCaretakerPinDialog({required this.controller});

  @override
  State<_SessionCaretakerPinDialog> createState() =>
      _SessionCaretakerPinDialogState();
}

class _SessionCaretakerPinDialogState
    extends State<_SessionCaretakerPinDialog> {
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
