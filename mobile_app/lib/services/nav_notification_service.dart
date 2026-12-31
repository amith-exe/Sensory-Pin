import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/nav_cue.dart';
import 'nav_cue_parser.dart';

/// Listens to Android's background NotificationListenerService for live Maps
/// walking navigation updates and exposes developer injection helpers.
class NavNotificationService {
  static const MethodChannel _methodChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/nav');
  static const EventChannel _eventChannel =
      EventChannel('com.sensorypin.sensory_pin_app/nav_events');

  final StreamController<NavCue> _cueController =
      StreamController<NavCue>.broadcast();
  Stream<NavCue> get cueStream => _cueController.stream;

  final StreamController<void> _clearedController =
      StreamController<void>.broadcast();
  Stream<void> get clearedStream => _clearedController.stream;

  StreamSubscription<dynamic>? _nativeSub;
  bool _isListening = false;

  /// Begin listening to live Maps notifications from native Android.
  Future<void> startListening() async {
    if (_isListening) return;
    _isListening = true;
    if (kIsWeb || !Platform.isAndroid) return;

    try {
      _nativeSub = _eventChannel.receiveBroadcastStream().listen(
        _handleNativeEvent,
        onError: (Object err) {
          debugPrint('[NAV] Event stream unavailable/error: $err');
        },
        cancelOnError: false,
      );
    } on MissingPluginException {
      debugPrint('[NAV] Native nav_events channel unavailable in current target');
    } catch (e) {
      debugPrint('[NAV] Failed to attach nav_events stream: $e');
    }
  }

  /// Check if the user granted Notification Access to Sensory-Pin in Android Settings.
  Future<bool> isNotificationAccessGranted() async {
    try {
      final granted = await _methodChannel
          .invokeMethod<bool>('isNotificationAccessGranted');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[NAV] Permission check failed: $e');
      return false;
    }
  }

  /// Open Android Notification Access system settings directly (no extra app page).
  Future<bool> openNotificationAccessSettings() async {
    try {
      final opened = await _methodChannel
          .invokeMethod<bool>('openNotificationAccessSettings');
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[NAV] Could not open Notification Access settings: $e');
      return false;
    }
  }

  /// Fetch latest cached navigation notification if one is already active.
  Future<NavCue?> getLatestNavCue() async {
    try {
      final payload = await _methodChannel
          .invokeMapMethod<String, dynamic>('getLatestNavNotification');
      if (payload == null) return null;
      return _parsePayload(payload);
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('[NAV] Error fetching latest nav notification: $e');
      return null;
    }
  }

  /// Parse a simulated Maps notification through the exact live parser.
  NavCue? parseDeveloperInstruction(
    String text, {
    String title = 'Google Maps (Dev)',
    String sourcePackage = 'com.google.android.apps.maps',
  }) {
    return NavCueParser.parse(
      title: title,
      text: text,
      sourcePackage: sourcePackage,
      isSimulated: true,
    );
  }

  /// Feed a simulated Maps notification into the broadcast cue stream.
  NavCue? injectDeveloperInstruction(
    String text, {
    String title = 'Google Maps (Dev)',
    String sourcePackage = 'com.google.android.apps.maps',
  }) {
    final cue = parseDeveloperInstruction(
      text,
      title: title,
      sourcePackage: sourcePackage,
    );
    if (cue != null && !_cueController.isClosed) {
      _cueController.add(cue);
    }
    return cue;
  }

  void _handleNativeEvent(dynamic event) {
    if (event is! Map) return;
    final map = Map<String, dynamic>.from(event);
    if (map['removed'] == true) {
      if (!_clearedController.isClosed) {
        _clearedController.add(null);
      }
      return;
    }

    final cue = _parsePayload(map);
    if (cue != null && !_cueController.isClosed) {
      _cueController.add(cue);
    }
  }

  NavCue? _parsePayload(Map<String, dynamic> map) {
    final tsMs = map['timestampMs'];
    final timestamp = tsMs is int
        ? DateTime.fromMillisecondsSinceEpoch(tsMs)
        : DateTime.now();
    return NavCueParser.parse(
      title: (map['title'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      subText: (map['subText'] as String?) ?? '',
      sourcePackage: (map['package'] as String?) ?? '',
      timestamp: timestamp,
    );
  }

  Future<void> dispose() async {
    _isListening = false;
    await _nativeSub?.cancel();
    _nativeSub = null;
    await _cueController.close();
    await _clearedController.close();
  }
}
