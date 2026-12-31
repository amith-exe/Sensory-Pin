import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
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
            _buildVideoWithOverlay(controller),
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
    final (IconData icon, Color accent) = switch (cue.direction) {
      NavDirection.left => (Icons.turn_left_rounded, AppTheme.primary),
      NavDirection.right => (Icons.turn_right_rounded, AppTheme.primary),
      NavDirection.straight => (Icons.straight_rounded, AppTheme.alertSafe),
      NavDirection.uTurn => (Icons.u_turn_left_rounded, AppTheme.primary),
      NavDirection.arrived => (Icons.flag_rounded, AppTheme.alertCaution),
      NavDirection.none => (Icons.navigation_rounded, AppTheme.textMuted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              cue.direction.code,
              style: TextStyle(
                color: accent,
                fontSize: 10,
                fontWeight: FontWeight.w700,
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
                color: AppTheme.textPrimary,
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
                fontWeight: FontWeight.w700,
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
      }
      return _buildPlaceholder(
        'Connecting to ESP32-S3 stream...\nEnsure 921,600 baud USB connection',
        Icons.usb_rounded,
      );
    } else if (controller.inputSource == InputSource.phoneCamera) {
      if (controller.cameraService.isInitialized) {
        return Center(
          child: CameraPreview(
            controller.cameraService.controller!,
            child: _buildDetectionOverlay(controller),
          ),
        );
      }
      return _buildPlaceholder(
        'Initializing device camera...',
        Icons.camera_alt_rounded,
      );
    } else {
      if (controller.cameraService.isInitialized) {
        return Center(
          child: CameraPreview(
            controller.cameraService.controller!,
            child: _buildDetectionOverlay(controller),
          ),
        );
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          _buildSyntheticGrid(),
          _buildDetectionOverlay(controller),
        ],
      );
    }
  }

  Widget _buildSyntheticGrid() {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.background,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTheme.iconBadge(
              Icons.radar_rounded,
              color: AppTheme.primary,
              size: 64,
              iconSize: 32,
              radius: 16,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: const Text(
                'Hardware Simulation Active',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Virtual 8x8 LiDAR depth & YOLO engine running',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(String message, IconData icon) {
    return Container(
      color: AppTheme.background,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTheme.iconBadge(
              icon,
              color: AppTheme.primary,
              size: 56,
              iconSize: 28,
              radius: 14,
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.primary,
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
        IconButton(
          onPressed: () {
            controller.stopPerception();
            Navigator.of(context).pop();
          },
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppTheme.textPrimary,
            size: 18,
          ),
          style: IconButton.styleFrom(
            backgroundColor: AppTheme.surface.withValues(alpha: 0.9),
            side: const BorderSide(color: AppTheme.borderSubtle),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppTheme.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Row(
            children: [
              const Icon(Icons.speed_rounded,
                  color: AppTheme.alertSafe, size: 14),
              const SizedBox(width: 5),
              Text(
                '${controller.currentFps.toStringAsFixed(1)} FPS',
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<YoloModelType>(
          initialValue: controller.activeModel,
          onSelected: (model) => controller.setYoloModel(model),
          color: AppTheme.surfaceLight,
          itemBuilder: (ctx) => const [
            PopupMenuItem(
              value: YoloModelType.yolov8n,
              child: Text('YOLOv8 Nano (Stable COCO 80)'),
            ),
            PopupMenuItem(
              value: YoloModelType.yolo26n,
              child: Text('YOLO26 Nano (Next-Gen)'),
            ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surface.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.memory_rounded,
                    color: AppTheme.primary, size: 14),
                const SizedBox(width: 5),
                Text(
                  controller.activeModel.code.toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Icon(Icons.arrow_drop_down,
                    color: AppTheme.primary, size: 16),
              ],
            ),
          ),
        ),
        const Spacer(),
        if (controller.cameraService.isInitialized)
          IconButton(
            onPressed: () => controller.flipCamera(),
            icon: const Icon(Icons.flip_camera_android_rounded,
                color: AppTheme.textPrimary, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: AppTheme.surface.withValues(alpha: 0.9),
              side: const BorderSide(color: AppTheme.borderSubtle),
            ),
          ),
        if (controller.inputSource != InputSource.simulator)
          IconButton(
            onPressed: () =>
                setState(() => _showDevLabInLiveMode = !_showDevLabInLiveMode),
            icon: Icon(
              Icons.tune_rounded,
              color: _showDevLabInLiveMode
                  ? AppTheme.primary
                  : AppTheme.textSecondary,
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: AppTheme.surface.withValues(alpha: 0.9),
              side: const BorderSide(color: AppTheme.borderSubtle),
            ),
          ),
        IconButton(
          onPressed: () => controller.toggleHaptics(),
          icon: Icon(
            controller.hapticsEnabled
                ? Icons.vibration_rounded
                : Icons.notifications_off_rounded,
            color: controller.hapticsEnabled
                ? AppTheme.primary
                : AppTheme.textMuted,
            size: 20,
          ),
          style: IconButton.styleFrom(
            backgroundColor: AppTheme.surface.withValues(alpha: 0.9),
            side: const BorderSide(color: AppTheme.borderSubtle),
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
        DistanceIndicator(
          distanceMm: controller.latestDistanceMm,
          alertLevel: controller.alertLevel,
          isCameraOnly: controller.inputSource == InputSource.phoneCamera,
          detectedCount: controller.detections.length,
        ),
        const Spacer(),
        Semantics(
          button: true,
          label: 'Open Gemini Visual Assistant',
          child: FloatingActionButton.small(
            heroTag: 'gemini_assistant',
            tooltip: 'Visual Assistant',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const GeminiAssistantScreen(),
                ),
              );
            },
            backgroundColor: AppTheme.primary,
            foregroundColor: AppTheme.onColorFor(AppTheme.primary),
            child: const Icon(Icons.center_focus_strong_rounded, size: 20),
          ),
        ),
        const SizedBox(width: 8),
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
          backgroundColor: AppTheme.surfaceLight,
          foregroundColor: AppTheme.textPrimary,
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
        FloatingActionButton(
          heroTag: 'stop_perception',
          onPressed: () {
            controller.stopPerception();
            Navigator.of(context).pop();
          },
          backgroundColor: AppTheme.alertDanger,
          foregroundColor: Colors.white,
          child: const Icon(Icons.stop_rounded, size: 28),
        ),
      ],
    );
  }
}
