import 'package:material_ui/material_ui.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';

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
        color: const Color(0xFF131926).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF00E5FF).withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
            blurRadius: 16,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar with Expand/Collapse toggle
          GestureDetector(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'SIMULATOR',
                    style: TextStyle(
                      color: Color(0xFF00E5FF),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Hardware Test Suite',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  controller.autoWalk ? 'AUTO-WALK: ON' : 'MANUAL',
                  style: TextStyle(
                    color: controller.autoWalk ? const Color(0xFF00FF66) : Colors.white60,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _isExpanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
                  color: const Color(0xFF00E5FF),
                  size: 20,
                ),
              ],
            ),
          ),

          if (_isExpanded) ...[
            const SizedBox(height: 10),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Distance Slider
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Virtual LiDAR Distance:',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                        Text(
                          '${controller.simulatedDistanceCm.toStringAsFixed(1)} cm',
                          style: const TextStyle(
                            color: Color(0xFF00E5FF),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: const Color(0xFF00E5FF),
                        inactiveTrackColor: Colors.white12,
                        thumbColor: Colors.white,
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                      ),
                      child: Slider(
                        value: controller.simulatedDistanceCm,
                        min: 15.0,
                        max: 300.0,
                        onChanged: (val) => controller.setSimulatedDistanceCm(val),
                      ),
                    ),

                    // Quick Preset Buttons
                    Row(
                      children: [
                        Expanded(
                          child: _PresetButton(
                            label: '35cm (DANGER)',
                            color: const Color(0xFFFF3366),
                            onTap: () => controller.setDistancePreset(35.0),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: '75cm (CAUTION)',
                            color: const Color(0xFFFFB800),
                            onTap: () => controller.setDistancePreset(75.0),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: '200cm (SAFE)',
                            color: const Color(0xFF00FF66),
                            onTap: () => controller.setDistancePreset(200.0),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    // Auto-Walk Toggle Button
                    OutlinedButton.icon(
                      onPressed: () => controller.toggleAutoWalk(),
                      icon: Icon(
                        controller.autoWalk ? Icons.pause_circle_rounded : Icons.directions_walk_rounded,
                        size: 16,
                        color: controller.autoWalk ? const Color(0xFFFF3366) : const Color(0xFF00E5FF),
                      ),
                      label: Text(
                        controller.autoWalk ? 'Stop Auto-Walk Simulation' : 'Start Auto-Walk Simulation',
                        style: TextStyle(
                          fontSize: 11,
                          color: controller.autoWalk ? const Color(0xFFFF3366) : const Color(0xFF00E5FF),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: controller.autoWalk ? const Color(0xFFFF3366) : const Color(0xFF00E5FF),
                          width: 1,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),

                    // Developer Nav-Haptic Lab (Zero New Pages)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'NAV HAPTICS LAB (DEV)',
                          style: TextStyle(
                            color: Color(0xFF00E5FF),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                        Text(
                          controller.lastMotorPacketPreview ?? 'ESP32 TX: IDLE',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      controller.lastHapticStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 10),
                    ),
                    const SizedBox(height: 8),

                    // 4 Direct Tactile Pattern Triggers
                    Row(
                      children: [
                        Expanded(
                          child: _PresetButton(
                            label: 'LEFT',
                            color: const Color(0xFF00E5FF),
                            onTap: () => controller.triggerDeveloperNavCue(NavDirection.left),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'RIGHT',
                            color: const Color(0xFF00E5FF),
                            onTap: () => controller.triggerDeveloperNavCue(NavDirection.right),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'STRAIGHT',
                            color: const Color(0xFF00FF66),
                            onTap: () => controller.triggerDeveloperNavCue(NavDirection.straight),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _PresetButton(
                            label: 'ARRIVED',
                            color: const Color(0xFFFFB800),
                            onTap: () => controller.triggerDeveloperNavCue(NavDirection.arrived),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Realistic Maps Notification Presets (Parser + Haptic + TX pipeline)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniChipButton(
                          label: 'Maps: "Turn left (35 m)"',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Turn left onto MG Road',
                            title: '35 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Maps: "Slight right (20 m)"',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Slight right toward Main St',
                            title: '20 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Maps: "Continue straight (120 m)"',
                          onTap: () => controller.simulateMapsNotificationText(
                            'Continue straight on 5th Ave',
                            title: '120 m',
                          ),
                        ),
                        _MiniChipButton(
                          label: 'Maps: "You have arrived"',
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
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.5), width: 1),
        ),
        alignment: Alignment.center,
      child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.bold,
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
