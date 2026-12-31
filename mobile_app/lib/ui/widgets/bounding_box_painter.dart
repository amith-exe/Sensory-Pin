import 'package:flutter/material.dart';
import '../../models/detection_result.dart';
import '../theme/app_theme.dart';

/// CustomPainter rendering assistive HUD bounding boxes, corner brackets,
/// class labels, and attached LiDAR distance tags on top of the live video feed.
class BoundingBoxPainter extends CustomPainter {
  final List<DetectionResult> detections;
  final Size frameSize;

  BoundingBoxPainter({
    required this.detections,
    required this.frameSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty) {
      _paintCentralCrosshairs(canvas, size);
      return;
    }

    for (final det in detections) {
      final rect = Rect.fromLTWH(
        det.left * size.width,
        det.top * size.height,
        det.width * size.width,
        det.height * size.height,
      );

      final color = det.boxColor;

      // 1. Draw corner brackets around object
      _paintCornerBrackets(canvas, rect, color);

      // 2. Draw label banner
      _paintLabelBanner(canvas, rect, det, color);
    }

    _paintCentralCrosshairs(canvas, size);
  }

  void _paintCornerBrackets(Canvas canvas, Rect rect, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final double cornerLen = (rect.width * 0.25).clamp(10.0, 30.0);

    // Top-Left
    canvas.drawLine(rect.topLeft, rect.topLeft + Offset(cornerLen, 0), paint);
    canvas.drawLine(rect.topLeft, rect.topLeft + Offset(0, cornerLen), paint);

    // Top-Right
    canvas.drawLine(rect.topRight, rect.topRight + Offset(-cornerLen, 0), paint);
    canvas.drawLine(rect.topRight, rect.topRight + Offset(0, cornerLen), paint);

    // Bottom-Left
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + Offset(cornerLen, 0), paint);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + Offset(0, -cornerLen), paint);

    // Bottom-Right
    canvas.drawLine(rect.bottomRight, rect.bottomRight + Offset(-cornerLen, 0), paint);
    canvas.drawLine(rect.bottomRight, rect.bottomRight + Offset(0, -cornerLen), paint);

    // Subtle shaded fill inside box
    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;
    canvas.drawRect(rect, fillPaint);
  }

  void _paintLabelBanner(Canvas canvas, Rect rect, DetectionResult det, Color color) {
    String text = '${det.label.toUpperCase()} ${(det.confidence * 100).toInt()}%';
    if (det.distanceCm != null) {
      text += ' | ${det.distanceCm!.toStringAsFixed(1)} cm';
    }

    final textSpan = TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.black,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
      ),
    );

    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    )..layout();

    final bannerRect = Rect.fromLTWH(
      rect.left,
      (rect.top - 22).clamp(0, double.infinity),
      textPainter.width + 12,
      20,
    );

    final bgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(bannerRect, const Radius.circular(4)),
      bgPaint,
    );

    textPainter.paint(
      canvas,
      Offset(bannerRect.left + 6, bannerRect.top + 2),
    );
  }

  void _paintCentralCrosshairs(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.primary.withValues(alpha: 0.30)
      ..strokeWidth = 1.0;

    final center = Offset(size.width / 2.0, size.height / 2.0);
    const double crossSize = 16.0;

    canvas.drawLine(
      center - const Offset(crossSize, 0),
      center + const Offset(crossSize, 0),
      paint,
    );
    canvas.drawLine(
      center - const Offset(0, crossSize),
      center + const Offset(0, crossSize),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) => true;
}
