import '../models/app_config.dart';
import '../models/nav_cue.dart';

/// Deterministic parser that converts Maps notification text into
/// directional haptic cues (LEFT, RIGHT, STRAIGHT, ARRIVED).
class NavCueParser {
  static final RegExp _arrivedPattern = RegExp(
    r'\b(arrived|you have reached|reached your destination|destination is on|at destination|you are at your destination)\b',
    caseSensitive: false,
  );

  static final RegExp _leftPattern = RegExp(
    r'\b((turn|keep|slight|sharp|bear|head|stay|take|make a)\s+left|left\s+(onto|toward|towards|at|on|into)|u-?turn)\b',
    caseSensitive: false,
  );

  static final RegExp _rightPattern = RegExp(
    r'\b((turn|keep|slight|sharp|bear|head|stay|take|make a)\s+right|right\s+(onto|toward|towards|at|on|into))\b',
    caseSensitive: false,
  );

  static final RegExp _straightPattern = RegExp(
    r'\b((continue|go|keep|walk|stay)\s+straight|straight\s+(ahead|on|onto|for)|continue\s+(on|onto|along|ahead|for)|head\s+(north|south|east|west|northeast|northwest|southeast|southwest)|follow\s+)\b',
    caseSensitive: false,
  );

  static final RegExp _distancePattern = RegExp(
    r'\b(\d+(?:\.\d+)?)\s*(km|m|ft|mi|yd)\b',
    caseSensitive: false,
  );

  /// Parse notification fields into a [NavCue], or null if not a directional cue.
  static NavCue? parse({
    required String title,
    required String text,
    String subText = '',
    String sourcePackage = '',
    DateTime? timestamp,
    bool isSimulated = false,
  }) {
    final cleanTitle = title.trim();
    final cleanText = text.trim();
    final cleanSub = subText.trim();
    final combined = '$cleanTitle $cleanText $cleanSub'.trim();
    if (combined.isEmpty) return null;

    final direction = _detectDirection(combined);
    if (direction == NavDirection.none) return null;

    final extractedDist = _extractDistance(cleanTitle) ?? _extractDistance(cleanText);

    return NavCue(
      direction: direction,
      rawTitle: cleanTitle,
      rawText: cleanText,
      distanceText: extractedDist?.text ?? '',
      distanceMeters: extractedDist?.meters,
      sourcePackage: sourcePackage,
      timestamp: timestamp ?? DateTime.now(),
      isSimulated: isSimulated,
    );
  }

  static NavDirection _detectDirection(String combined) {
    if (_arrivedPattern.hasMatch(combined)) {
      return NavDirection.arrived;
    }

    final leftMatch = _leftPattern.firstMatch(combined);
    final rightMatch = _rightPattern.firstMatch(combined);
    if (leftMatch != null && rightMatch != null) {
      return leftMatch.start <= rightMatch.start
          ? NavDirection.left
          : NavDirection.right;
    }
    if (leftMatch != null) return NavDirection.left;
    if (rightMatch != null) return NavDirection.right;

    if (_straightPattern.hasMatch(combined)) {
      return NavDirection.straight;
    }
    return NavDirection.none;
  }

  static ({String text, int meters})? _extractDistance(String input) {
    if (input.isEmpty) return null;
    final match = _distancePattern.firstMatch(input);
    if (match == null) return null;

    final rawValue = double.tryParse(match.group(1) ?? '');
    final unit = (match.group(2) ?? '').toLowerCase();
    if (rawValue == null) return null;

    double meters;
    switch (unit) {
      case 'km':
        meters = rawValue * 1000.0;
        break;
      case 'm':
        meters = rawValue;
        break;
      case 'ft':
        meters = rawValue * 0.3048;
        break;
      case 'yd':
        meters = rawValue * 0.9144;
        break;
      case 'mi':
        meters = rawValue * 1609.34;
        break;
      default:
        return null;
    }

    return (
      text: '${match.group(1)} $unit',
      meters: meters.round(),
    );
  }
}
