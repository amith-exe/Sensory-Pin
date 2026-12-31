import 'package:flutter/material.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';

/// Real-time distance indicator card displaying numerical distance in centimeters
/// and semantic proximity status (or active YOLO count in camera-only mode).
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
      alertColor = AppTheme.primary;
      statusText = 'Camera YOLO';
      statusIcon = Icons.center_focus_strong_rounded;
    } else {
      switch (alertLevel) {
        case AlertLevel.danger:
          alertColor = AppTheme.alertDanger;
          statusText = 'Critical Proximity';
          statusIcon = Icons.warning_amber_rounded;
          break;
        case AlertLevel.caution:
          alertColor = AppTheme.alertCaution;
          statusText = 'Caution Obstacle';
          statusIcon = Icons.info_outline_rounded;
          break;
        case AlertLevel.safe:
          alertColor = AppTheme.alertSafe;
          statusText = 'Clear Path';
          statusIcon = Icons.check_circle_outline_rounded;
          break;
        case AlertLevel.unknown:
          alertColor = AppTheme.textMuted;
          statusText = 'No Target';
          statusIcon = Icons.radar_rounded;
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: alertColor.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTheme.iconBadge(
            statusIcon,
            color: alertColor,
            size: 38,
            iconSize: 20,
          ),
          const SizedBox(width: 11),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                statusText,
                style: TextStyle(
                  color: alertColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              if (isCameraOnly)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$detectedCount',
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      detectedCount == 1 ? 'object' : 'objects',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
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
                        color: AppTheme.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'cm',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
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
