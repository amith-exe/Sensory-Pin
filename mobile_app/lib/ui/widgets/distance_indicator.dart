import 'package:material_ui/material_ui.dart';
import '../../models/app_config.dart';

/// Real-time distance indicator card displaying numerical distance in centimeters
/// and color-coded proximity warnings (or active YOLO count in camera-only mode).
class DistanceIndicator extends StatelessWidget {
  final int distanceMm;
  final AlertLevel alertLevel;
  final bool isCameraOnly;
  final int detectedCount;

  const DistanceIndicator({
    super.key,
    required this.distanceMm,
    required this.alertLevel,
    this.isCameraOnly = false,
    this.detectedCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final double distCm = distanceMm > 0 ? distanceMm / 10.0 : 0.0;

    Color alertColor;
    String statusText;
    IconData statusIcon;

    if (isCameraOnly) {
      alertColor = const Color(0xFF00E5FF);
      statusText = 'CAMERA YOLO MODE';
      statusIcon = Icons.center_focus_strong_rounded;
    } else {
      switch (alertLevel) {
        case AlertLevel.danger:
          alertColor = const Color(0xFFFF3366);
          statusText = 'CRITICAL PROXIMITY';
          statusIcon = Icons.warning_amber_rounded;
          break;
        case AlertLevel.caution:
          alertColor = const Color(0xFFFFB800);
          statusText = 'CAUTION OBSTACLE';
          statusIcon = Icons.info_outline_rounded;
          break;
        case AlertLevel.safe:
          alertColor = const Color(0xFF00FF66);
          statusText = 'CLEAR PATH';
          statusIcon = Icons.check_circle_outline_rounded;
          break;
        case AlertLevel.unknown:
          alertColor = Colors.grey;
          statusText = 'NO TARGET IN FOV';
          statusIcon = Icons.radar_rounded;
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF131926).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: alertColor.withValues(alpha: 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: alertColor.withValues(alpha: 0.15),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon, color: alertColor, size: 28),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                statusText,
                style: TextStyle(
                  color: alertColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              if (isCameraOnly)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$detectedCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      detectedCount == 1 ? 'object' : 'objects',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      distanceMm > 0 ? distCm.toStringAsFixed(1) : '--',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'cm',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
