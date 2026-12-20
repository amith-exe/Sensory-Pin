import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../widgets/bounding_box_painter.dart';
import '../widgets/distance_indicator.dart';
import '../widgets/simulator_control_panel.dart';
import '../widgets/virtual_switch_bar.dart';
import 'gemini_assistant_screen.dart';

/// Live perception HUD screen streaming video from the ESP32-S3 (or phone camera),
/// displaying real-time ONNX YOLO bounding box predictions, LiDAR proximity warnings,
/// and active background Maps navigation haptic cues.
class PerceptionHudScreen extends StatefulWidget {
  const PerceptionHudScreen({super.key});

  @override
  State<PerceptionHudScreen> createState() => _PerceptionHudScreenState();
}

class _PerceptionHudScreenState extends State<PerceptionHudScreen> {
  bool _showDevLabInLiveMode = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final showDevPanel = controller.inputSource == InputSource.simulator ||
        _showDevLabInLiveMode;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video + Synchronized YOLO Bounding Box Layer
            _buildVideoWithOverlay(controller),

            // 2. Top Telemetry & Control Bar + Compact Nav Cue Pill
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopTelemetryBar(context, controller),
                  if (controller.navCueEnabled &&
                      controller.latestNavCue != null) ...[
                    const SizedBox(height: 8),
                    _buildNavCueBanner(controller),
                  ],
                ],
              ),
            ),

            // 3. Bottom Distance & Control Bar with Developer Simulator Panel
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showDevPanel) ...[
                    VirtualSwitchBar(controller: controller),
                    SimulatorControlPanel(controller: controller),
                  ],
                  _buildBottomControlBar(context, controller),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavCueBanner(PerceptionController controller) {
    final cue = controller.latestNavCue!;
    final IconData icon;
    final Color accent;
    switch (cue.direction) {
      case NavDirection.left:
        icon = Icons.turn_left_rounded;
        accent = const Color(0xFF00E5FF);
        break;
      case NavDirection.right:
        icon = Icons.turn_right_rounded;
        accent = const Color(0xFF00E5FF);
        break;
      case NavDirection.straight:
        icon = Icons.straight_rounded;
        accent = const Color(0xFF00FF66);
        break;
      case NavDirection.uTurn:
        icon = Icons.u_turn_left_rounded;
        accent = const Color(0xFF00E5FF);
        break;
      case NavDirection.arrived:
        icon = Icons.flag_rounded;
        accent = const Color(0xFFFFB800);
        break;
      case NavDirection.none:
        icon = Icons.navigation_rounded;
        accent = Colors.white54;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF131926).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              cue.direction.code,
              style: TextStyle(
                color: accent,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              cue.displayInstruction,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (cue.distanceText.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              cue.distanceText,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetectionOverlay(PerceptionController controller) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: BoundingBoxPainter(
            detections: controller.detections,
            frameSize: Size(constraints.maxWidth, constraints.maxHeight),
          ),
        );
      },
    );
  }

  Widget _buildVideoWithOverlay(PerceptionController controller) {
    if (controller.inputSource == InputSource.esp32Usb) {
      if (controller.latestFrame != null &&
          controller.latestFrame!.imageBytes.isNotEmpty) {
        return Center(
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(
                  controller.latestFrame!.imageBytes,
                  gaplessPlayback: true,
                  fit: BoxFit.fill,
                  errorBuilder: (ctx, err, stack) => _buildPlaceholder(
                    'Stream decode error',
                    Icons.broken_image_rounded,
                  ),
                ),
                _buildDetectionOverlay(controller),
              ],
            ),
          ),
        );
      } else {
        return _buildPlaceholder(
          'Connecting to ESP32-S3 Stream...\nEnsure 921,600 baud USB connection',
          Icons.usb_rounded,
        );
      }
    } else if (controller.inputSource == InputSource.phoneCamera) {
      if (controller.cameraService.isInitialized) {
        return Center(
          child: CameraPreview(
            controller.cameraService.controller!,
            child: _buildDetectionOverlay(controller),
          ),
        );
      } else {
        return _buildPlaceholder(
          'Initializing Device Camera...',
          Icons.camera_alt_rounded,
        );
      }
    } else {
      // Simulator Mode: Use camera + real YOLO if available, otherwise synthetic radar grid
      if (controller.cameraService.isInitialized) {
        return Center(
          child: CameraPreview(
            controller.cameraService.controller!,
            child: _buildDetectionOverlay(controller),
          ),
        );
      } else {
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildSyntheticGrid(),
            _buildDetectionOverlay(controller),
          ],
        );
      }
    }
  }

  Widget _buildSyntheticGrid() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 1.0,
          colors: [
            Color(0xFF10192A),
            Color(0xFF080D16),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.radar_rounded,
              color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
              size: 72,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'HARDWARE SIMULATION ACTIVE',
                style: TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Virtual 8x8 LiDAR depth & YOLO engine running',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(String message, IconData icon) {
    return Container(
      color: const Color(0xFF090D16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                color: const Color(0xFF00E5FF).withValues(alpha: 0.6), size: 48),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF00E5FF),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopTelemetryBar(
      BuildContext context, PerceptionController controller) {
    return Row(
      children: [
        // Back Button
        IconButton(
          onPressed: () {
            controller.stopPerception();
            Navigator.of(context).pop();
          },
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xFF131926).withValues(alpha: 0.85),
            padding: const EdgeInsets.all(8),
          ),
        ),
        const SizedBox(width: 8),

        // FPS Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF131926).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              const Icon(Icons.speed_rounded, color: Color(0xFF00FF66), size: 14),
              const SizedBox(width: 5),
              Text(
                '${controller.currentFps.toStringAsFixed(1)} FPS',
                style: const TextStyle(
                  color: Color(0xFF00FF66),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),

        // Model Switcher Pill
        PopupMenuButton<YoloModelType>(
          initialValue: controller.activeModel,
          onSelected: (model) => controller.setYoloModel(model),
          color: const Color(0xFF1A2338),
          itemBuilder: (ctx) => [
            const PopupMenuItem(
              value: YoloModelType.yolov8n,
              child: Text('YOLOv8 Nano (Stable COCO 80)'),
            ),
            const PopupMenuItem(
              value: YoloModelType.yolo26n,
              child: Text('YOLO26 Nano (Next-Gen)'),
            ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF131926).withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.psychology_rounded,
                    color: Color(0xFF00E5FF), size: 14),
                const SizedBox(width: 5),
                Text(
                  controller.activeModel.code.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Icon(Icons.arrow_drop_down,
                    color: Color(0xFF00E5FF), size: 16),
              ],
            ),
          ),
        ),

        const Spacer(),

        // Flip Camera (If phone camera or simulator)
        if (controller.cameraService.isInitialized)
          IconButton(
            onPressed: () => controller.flipCamera(),
            icon: const Icon(Icons.flip_camera_android_rounded,
                color: Colors.white, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF131926).withValues(alpha: 0.85),
            ),
          ),

        // Dev Lab Toggle (for live camera / ESP32 developer testing)
        if (controller.inputSource != InputSource.simulator)
          IconButton(
            onPressed: () =>
                setState(() => _showDevLabInLiveMode = !_showDevLabInLiveMode),
            icon: Icon(
              Icons.tune_rounded,
              color: _showDevLabInLiveMode
                  ? const Color(0xFF00E5FF)
                  : Colors.white60,
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF131926).withValues(alpha: 0.85),
            ),
          ),

        // Haptic Toggle Button
        IconButton(
          onPressed: () => controller.toggleHaptics(),
          icon: Icon(
            controller.hapticsEnabled
                ? Icons.vibration_rounded
                : Icons.notifications_off_rounded,
            color: controller.hapticsEnabled
                ? const Color(0xFF00E5FF)
                : Colors.white38,
            size: 20,
          ),
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xFF131926).withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomControlBar(
      BuildContext context, PerceptionController controller) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Real-time LiDAR Distance Gauge
        DistanceIndicator(
          distanceMm: controller.latestDistanceMm,
          alertLevel: controller.alertLevel,
          isCameraOnly: controller.inputSource == InputSource.phoneCamera,
          detectedCount: controller.detections.length,
        ),

        const Spacer(),

        // Gemini Visual Assistant Entry Button
        Semantics(
          button: true,
          label: 'Open Gemini Visual Assistant',
          child: FloatingActionButton.small(
            heroTag: 'gemini_assistant',
            tooltip: 'Gemini Visual Assistant',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const GeminiAssistantScreen(),
                ),
              );
            },
            backgroundColor: const Color(0xFF00E5FF),
            foregroundColor: Colors.black,
            child: const Text(
              'GEMINI',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Source Switch Button (ESP32 USB <-> Phone Camera <-> Simulator)
        FloatingActionButton.small(
          heroTag: 'switch_source',
          onPressed: () {
            InputSource nextSource;
            if (controller.inputSource == InputSource.esp32Usb) {
              nextSource = InputSource.phoneCamera;
            } else if (controller.inputSource == InputSource.phoneCamera) {
              nextSource = InputSource.simulator;
            } else {
              nextSource = InputSource.esp32Usb;
            }
            controller.setInputSource(nextSource);
          },
          backgroundColor: const Color(0xFF1E2638),
          foregroundColor: const Color(0xFF00E5FF),
          child: Icon(
            controller.inputSource == InputSource.esp32Usb
                ? Icons.usb_rounded
                : controller.inputSource == InputSource.phoneCamera
                    ? Icons.camera_alt_rounded
                    : Icons.developer_mode_rounded,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),

        // Stop / Disconnect Button
        FloatingActionButton(
          heroTag: 'stop_perception',
          onPressed: () {
            controller.stopPerception();
            Navigator.of(context).pop();
          },
          backgroundColor: const Color(0xFFFF3366),
          foregroundColor: Colors.white,
          child: const Icon(Icons.stop_rounded, size: 28),
        ),
      ],
    );
  }
}
