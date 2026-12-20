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

  NavCue({
    required this.direction,
    String? rawTitle,
    String? rawText,
    String? instruction,
    this.distanceText = '',
    this.distanceMeters,
    this.sourcePackage = '',
    DateTime? timestamp,
    this.isSimulated = false,
  })  : rawTitle = rawTitle ?? '',
        rawText = rawText ?? instruction ?? '',
        timestamp = timestamp ?? DateTime.now();

  String get displayInstruction {
    if (rawText.isNotEmpty) return rawText;
    if (rawTitle.isNotEmpty) return rawTitle;
    return direction.label;
  }

  String get instruction => displayInstruction;

  String get normalizedManeuverKey {
    final normalized = displayInstruction
        .toLowerCase()
        .replaceAll(RegExp(r'\b\d+(?:\.\d+)?\s*(km|m|ft|mi|yd)\b'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '${direction.code}|$normalized';
  }
}
