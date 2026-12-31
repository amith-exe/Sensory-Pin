import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable tonal rounded-square icon badge styled for Tactile Graphite.
class AppIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final double radius;

  const AppIconBadge({
    super.key,
    required this.icon,
    this.color = AppTheme.primary,
    this.size = 40,
    this.iconSize = 20,
    this.radius = 10,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: color.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}
