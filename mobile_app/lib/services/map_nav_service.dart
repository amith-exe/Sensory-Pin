import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';

/// Bridge to Android [MapNavListenerService] for Google Maps turn notifications
/// and notification-listener permission checks.
class MapNavService {
  static const MethodChannel _assistiveChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/assistive');
  static const EventChannel _navEventChannel =
      EventChannel('com.sensorypin.sensory_pin_app/map_nav_events');

  Stream<NavCue>? _navCueStream;

  Stream<NavCue> get navCues {
    if (kIsWeb || !Platform.isAndroid) {
      return const Stream.empty();
    }
    _navCueStream ??= _navEventChannel
        .receiveBroadcastStream()
        .map((event) {
          if (event is Map) {
            final title = event['title'] as String? ?? '';
            final text = event['text'] as String? ?? '';
            return parseGoogleMapsNotification(title: title, text: text);
          }
          return null;
        })
        .where((cue) => cue != null)
        .cast<NavCue>()
        .handleError((Object error) {
          debugPrint('[MapNavService] Event stream error: $error');
        });
    return _navCueStream!;
  }

  Future<bool> hasNotificationAccess() async {
    try {
      return await _assistiveChannel
              .invokeMethod<bool>('hasMapNotificationAccess') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationAccessSettings() async {
    try {
      await _assistiveChannel.invokeMethod<void>('openMapNotificationSettings');
    } on MissingPluginException {
      // Expected in tests
    } catch (e) {
      debugPrint('[MapNavService] openSettings error: $e');
    }
  }

  /// Parse Google Maps notification title/text into a [NavCue].
  static NavCue? parseGoogleMapsNotification({
    required String title,
    required String text,
  }) {
    final combined = '$title $text'.trim();
    if (combined.isEmpty) return null;
    final lower = combined.toLowerCase();

    NavDirection? direction;
    if (lower.contains('u-turn') || lower.contains('u turn')) {
      direction = NavDirection.uTurn;
    } else if (lower.contains('arrived') || lower.contains('destination')) {
      direction = NavDirection.arrived;
    } else if (lower.contains('left')) {
      direction = NavDirection.left;
    } else if (lower.contains('right')) {
      direction = NavDirection.right;
    } else if (lower.contains('straight') ||
        lower.contains('head ') ||
        lower.contains('continue')) {
      direction = NavDirection.straight;
    }

    if (direction == null) return null;

    int? distanceMeters;
    final matchMeters = RegExp(r'(\d+)\s*m\b').firstMatch(lower);
    if (matchMeters != null) {
      distanceMeters = int.tryParse(matchMeters.group(1)!);
    } else {
      final matchKm = RegExp(r'(\d+(?:\.\d+)?)\s*km\b').firstMatch(lower);
      if (matchKm != null) {
        final km = double.tryParse(matchKm.group(1)!);
        if (km != null) distanceMeters = (km * 1000).round();
      } else {
        final matchFt = RegExp(r'(\d+)\s*ft\b').firstMatch(lower);
        if (matchFt != null) {
          final ft = int.tryParse(matchFt.group(1)!);
          if (ft != null) distanceMeters = (ft * 0.3048).round();
        }
      }
    }

    final instruction = text.trim().isNotEmpty ? text.trim() : title.trim();
    return NavCue(
      direction: direction,
      instruction: instruction,
      distanceMeters: distanceMeters,
    );
  }
}
