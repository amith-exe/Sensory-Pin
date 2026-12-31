import 'package:flutter/material.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';

/// Floating interactive simulator control panel allowing team members
/// to test distance thresholds, auto-walk proximity oscillation,
/// and YOLO models without physical ESP32-S3 or LiDAR hardware.
class SimulatorControlPanel extends StatefulWidget {
  final PerceptionController controller;

  const SimulatorControlPanel({
    super.key,
    required this.controller,
  });

  @override
  State<SimulatorControlPanel> createState() => _SimulatorControlPanelState();
}

class _SimulatorControlPanelState extends State<SimulatorControlPanel> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Simulator',
                    style: TextStyle(
                      color: AppTheme.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Hardware Test Suite',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  controller.autoWalk ? 'Auto-Walk' : 'Manual',
                  style: TextStyle(
                    color: controller.autoWalk
                        ? AppTheme.alertSafe
                        : AppTheme.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _isExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_up_rounded,
                  color: AppTheme.textSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
          if (_isExpanded) ...[
            const SizedBox(height: 10),
            const Divider(color: AppTheme.borderSubtle, height: 1),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Virtual LiDAR Distance',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          '${controller.simulatedDistanceCm.toStringAsFixed(1)} cm',
                          style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: controller.simulatedDistanceCm,
                      min: 15.0,
                      max: 300.0,
                      onChanged: (val) =>
                          controller.setSimulatedDistanceCm(val),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _PresetButton(
                            label: '35cm Danger',
                            color: AppTheme.alertDanger,
                            onTap: () => controller.setDistancePreset(35.0),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: '75cm Caution',
                            color: AppTheme.alertCaution,
                            onTap: () => controller.setDistancePreset(75.0),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: '200cm Safe',
                            color: AppTheme.alertSafe,
                            onTap: () => controller.setDistancePreset(200.0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => controller.toggleAutoWalk(),
                      icon: Icon(
                        controller.autoWalk
                            ? Icons.pause_circle_rounded
                            : Icons.directions_walk_rounded,
                        size: 16,
                        color: controller.autoWalk
                            ? AppTheme.alertDanger
                            : AppTheme.primary,
                      ),
                      label: Text(
                        controller.autoWalk
                            ? 'Stop Auto-Walk Simulation'
                            : 'Start Auto-Walk Simulation',
                        style: TextStyle(
                          fontSize: 11,
                          color: controller.autoWalk
                              ? AppTheme.alertDanger
                              : AppTheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: controller.autoWalk
                              ? AppTheme.alertDanger.withValues(alpha: 0.6)
                              : AppTheme.primary.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Divider(color: AppTheme.borderSubtle, height: 1),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Nav Haptics Lab',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          controller.lastMotorPacketPreview ?? 'TX: Idle',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      controller.lastHapticStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _PresetButton(
                            label: 'Left',
                            color: AppTheme.primary,
                            onTap: () => controller
                                .triggerDeveloperNavCue(NavDirection.left),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'Right',
                            color: AppTheme.primary,
                            onTap: () => controller
                                .triggerDeveloperNavCue(NavDirection.right),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'Straight',
                            color: AppTheme.alertSafe,
                            onTap: () => controller
                                .triggerDeveloperNavCue(NavDirection.straight),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'Arrived',
                            color: AppTheme.alertCaution,
                            onTap: () => controller
                                .triggerDeveloperNavCue(NavDirection.arrived),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniChipButton(
                          label: 'Turn left (35 m)',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Turn left onto MG Road',
                            title: '35 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Slight right (20 m)',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Slight right toward Main St',
                            title: '20 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Straight (120 m)',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Continue straight on 5th Ave',
                            title: '120 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Arrived',
                          onTap: () => controller.simulateMapsNotificationText(
                            'You have arrived at your destination',
                            title: 'Arrived',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PresetButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PresetButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _MiniChipButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MiniChipButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
