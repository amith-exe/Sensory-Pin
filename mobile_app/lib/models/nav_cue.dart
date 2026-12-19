import 'app_config.dart';

/// Parsed turn-by-turn walking navigation cue extracted from
/// background Maps notifications or developer test injections.
class NavCue {
  final NavDirection direction;
  final String rawTitle;
  final String rawText;
  final String distanceText;
  final int? distanceMeters;
  final String sourcePackage;
  final DateTime timestamp;
  final bool isSimulated;

  const NavCue({
    required this.direction,
    required this.rawTitle,
    required this.rawText,
    this.distanceText = '',
    this.distanceMeters,
    this.sourcePackage = '',
    required this.timestamp,
    this.isSimulated = false,
  });

  String get displayInstruction {
    if (rawText.isNotEmpty) return rawText;
    if (rawTitle.isNotEmpty) return rawTitle;
    return direction.label;
  }

  String get normalizedManeuverKey {
    final normalized = displayInstruction
        .toLowerCase()
        .replaceAll(RegExp(r'\b\d+(?:\.\d+)?\s*(km|m|ft|mi|yd)\b'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '${direction.code}|$normalized';
  }
}
