import 'package:flutter/material.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';

/// Compact virtual ESP32-S3 tactile switch & Call/Maps QA test bar
/// for Developer / Simulator mode.
class VirtualSwitchBar extends StatelessWidget {
  final PerceptionController controller;

  const VirtualSwitchBar({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasCall = controller.callStatus != CallStatus.idle;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.accentNeon.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.accentNeon.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'VIRTUAL PIN SWITCHES',
                  style: TextStyle(
                    color: AppTheme.accentNeon,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  controller.lastSwitchEvent?.displayLabel ?? 'Hold BTN1/BTN3 for long-press',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 3 Tactile Switch Simulators
          Row(
            children: [
              Expanded(
                child: _SwitchChip(
                  label: 'BTN1: Action',
                  color: AppTheme.primaryCyan,
                  onTap: () => controller.handleHardwareSwitchEvent(
                    HardwareSwitchEvent(button: HardwareSwitchButton.action),
                  ),
                  onLongPress: () => controller.handleHardwareSwitchEvent(
                    HardwareSwitchEvent(
                      button: HardwareSwitchButton.action,
                      action: HardwareSwitchAction.longPress,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SwitchChip(
                  label: 'BTN2: Mode',
                  color: AppTheme.alertCaution,
                  onTap: () => controller.handleHardwareSwitchEvent(
                    HardwareSwitchEvent(button: HardwareSwitchButton.mode),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SwitchChip(
                  label: 'BTN3: Nav/SOS',
                  color: AppTheme.alertDanger,
                  onTap: () => controller.handleHardwareSwitchEvent(
                    HardwareSwitchEvent(button: HardwareSwitchButton.navSos),
                  ),
                  onLongPress: () => controller.handleHardwareSwitchEvent(
                    HardwareSwitchEvent(
                      button: HardwareSwitchButton.navSos,
                      action: HardwareSwitchAction.longPress,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Map Turn Sim Triggers + Call Sim
          Row(
            children: [
              _MiniSimButton(
                label: 'L',
                tooltip: 'Simulate Left Turn',
                color: AppTheme.primaryCyan,
                onTap: () => controller.simulateNavCue(NavDirection.left),
              ),
              const SizedBox(width: 4),
              _MiniSimButton(
                label: 'C',
                tooltip: 'Simulate Straight',
                color: AppTheme.primaryCyan,
                onTap: () => controller.simulateNavCue(NavDirection.straight),
              ),
              const SizedBox(width: 4),
              _MiniSimButton(
                label: 'R',
                tooltip: 'Simulate Right Turn',
                color: AppTheme.primaryCyan,
                onTap: () => controller.simulateNavCue(NavDirection.right),
              ),
              const SizedBox(width: 4),
              _MiniSimButton(
                label: 'Done',
                tooltip: 'Simulate Arrived',
                color: AppTheme.alertSafe,
                onTap: () => controller.simulateNavCue(NavDirection.arrived),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  button: true,
                  label: hasCall ? 'End simulated call' : 'Simulate incoming call',
                  child: InkWell(
                    onTap: () {
                      if (hasCall) {
                        controller.rejectOrEndCall();
                      } else {
                        controller.simulateIncomingCall(caller: 'Caregiver');
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.callAccent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.callAccent.withValues(alpha: 0.7),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        hasCall ? 'End Call' : 'Sim Call',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.callAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SwitchChip extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _SwitchChip({
    required this.label,
    required this.color,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.55)),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSimButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _MiniSimButton({
    required this.label,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 34),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
