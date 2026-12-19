import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import 'perception_hud_screen.dart';

/// Developer Mode Dashboard screen allowing engineers to select the YOLO model
/// (YOLOv8n vs YOLO26n), choose the video source (ESP32-S3 USB vs Phone Camera vs Simulator),
/// and launch the live perception HUD.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Semantics(
          button: true,
          label: 'Back to User Mode',
          child: IconButton(
            constraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
            tooltip: 'Back to User Mode',
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
            ),
            onPressed: () {
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              }
            },
          ),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF00E5FF), width: 1),
              ),
              child: const Text(
                'DEVELOPER MODE',
                style: TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'v1.0.0-alpha',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Exit back to End-User Mode
            if (Navigator.of(context).canPop()) ...[
              Semantics(
                button: true,
                label: 'Return to User Mode',
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.accessibility_new_rounded, size: 18),
                    label: const Text('Back to User Mode'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF00E5FF),
                      minimumSize: const Size(48, 48),
                      side: BorderSide(
                        color: const Color(0xFF00E5FF).withValues(alpha: 0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            // Hero Header Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF131926), Color(0xFF1A2338)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.radar_rounded,
                          color: Color(0xFF00E5FF),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Assistive Perception System',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Dual-Core ESP32-S3 + VL53L5CX LiDAR Engine',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Streams synchronized OV2640 camera frames and 8x8 ToF depth telemetry over USB-C OTG at 921,600 baud, running on-device YOLO object detection and real-time obstacle proximity warnings.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Section 1: YOLO Model Selection
            const Text(
              '1. SELECT OBJECT DETECTION MODEL',
              style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _ModelSelectionCard(
                    model: YoloModelType.yolov8n,
                    isSelected: controller.activeModel == YoloModelType.yolov8n,
                    badgeText: 'STABLE',
                    badgeColor: const Color(0xFF00FF66),
                    onTap: () => controller.setYoloModel(YoloModelType.yolov8n),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ModelSelectionCard(
                    model: YoloModelType.yolo26n,
                    isSelected: controller.activeModel == YoloModelType.yolo26n,
                    badgeText: 'NEXT-GEN',
                    badgeColor: const Color(0xFF00E5FF),
                    onTap: () => controller.setYoloModel(YoloModelType.yolo26n),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Section 2: Input Source Toggle
            const Text(
              '2. SELECT VIDEO & DEPTH SOURCE',
              style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 12),

            _SourceOptionTile(
              source: InputSource.esp32Usb,
              icon: Icons.usb_rounded,
              title: 'ESP32-S3 Stream (Wired USB-OTG)',
              subtitle: 'OV2640 camera + VL53L5CX LiDAR depth via USB @ 921,600 baud',
              isSelected: controller.inputSource == InputSource.esp32Usb,
              onTap: () => controller.setInputSource(InputSource.esp32Usb),
            ),
            const SizedBox(height: 10),
            _SourceOptionTile(
              source: InputSource.phoneCamera,
              icon: Icons.camera_alt_rounded,
              title: 'Phone Inbuilt Camera',
              subtitle: 'Device camera for standalone YOLO object detection testing',
              isSelected: controller.inputSource == InputSource.phoneCamera,
              onTap: () => controller.setInputSource(InputSource.phoneCamera),
            ),
            const SizedBox(height: 10),
            _SourceOptionTile(
              source: InputSource.simulator,
              icon: Icons.developer_mode_rounded,
              title: 'Virtual Hardware Simulator (No Hardware)',
              subtitle: 'Test all features: interactive distance slider, auto-walk & YOLO models',
              isSelected: controller.inputSource == InputSource.simulator,
              onTap: () => controller.setInputSource(InputSource.simulator),
            ),

            const SizedBox(height: 28),

            // Start Button
            ElevatedButton(
              onPressed: () async {
                final success = await controller.startPerception();
                if (context.mounted && (success || controller.inputSource == InputSource.phoneCamera)) {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (ctx) => const PerceptionHudScreen(),
                    ),
                  );
                } else if (context.mounted && controller.errorMessage != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(controller.errorMessage!),
                      backgroundColor: const Color(0xFFFF3366),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00E5FF),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.power_settings_new_rounded, size: 22),
                  SizedBox(width: 10),
                  Text(
                    'START HARDWARE & PERCEPTION',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),

            if (controller.errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3366).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFF3366), width: 1),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Color(0xFFFF3366), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        controller.errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFFF3366),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1B2438) : const Color(0xFF131926),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E5FF) : Colors.white12,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00E5FF).withValues(alpha: 0.2),
                    blurRadius: 10,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Icon(
                  isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                  color: isSelected ? const Color(0xFF00E5FF) : Colors.white30,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              model.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              model.description,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 11,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceOptionTile extends StatelessWidget {
  final InputSource source;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _SourceOptionTile({
    required this.source,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1B2438) : const Color(0xFF131926),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFF00E5FF) : Colors.white12,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF00E5FF).withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isSelected ? const Color(0xFF00E5FF) : Colors.white54,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              color: isSelected ? const Color(0xFF00E5FF) : Colors.white30,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
