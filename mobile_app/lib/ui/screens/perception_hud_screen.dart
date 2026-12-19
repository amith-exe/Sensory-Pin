import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../widgets/bounding_box_painter.dart';
import '../widgets/distance_indicator.dart';
import '../widgets/simulator_control_panel.dart';
import '../widgets/virtual_switch_bar.dart';

/// Live perception HUD screen streaming video from the ESP32-S3 (or phone camera),
/// displaying real-time ONNX YOLO bounding box predictions and LiDAR proximity warnings.
class PerceptionHudScreen extends StatelessWidget {
  const PerceptionHudScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video + Synchronized YOLO Bounding Box Layer
            _buildVideoWithOverlay(controller),

            // 2. Top Telemetry & Control Bar
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: _buildTopTelemetryBar(context, controller),
            ),

            // 3. Bottom Distance & Control Bar with Simulator Panel
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (controller.inputSource == InputSource.simulator) ...[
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
