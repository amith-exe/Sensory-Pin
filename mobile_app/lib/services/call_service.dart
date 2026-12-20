import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';

class NativeCallEvent {
  final CallStatus status;
  final String? caller;

  const NativeCallEvent({
    required this.status,
    this.caller,
  });
}

/// Bridge to Android [CallManagerPlugin] for incoming/active call detection,
/// answering/rejecting/ending calls, mute toggle, and Caretaker SOS dialing.
class CallService {
  static const MethodChannel _methodChannel =
      MethodChannel('com.sensorypin.sensory_pin_app/calls');
  static const EventChannel _eventChannel =
      EventChannel('com.sensorypin.sensory_pin_app/call_events');

  Stream<NativeCallEvent>? _callEventStream;

  Stream<NativeCallEvent> get callEvents {
    if (kIsWeb || !Platform.isAndroid) {
      return const Stream.empty();
    }
    _callEventStream ??= _eventChannel.receiveBroadcastStream().map((event) {
      if (event is Map) {
        final state = (event['state'] as String? ?? 'idle').toLowerCase();
        final caller = event['caller'] as String?;
        final status = switch (state) {
          'ringing' => CallStatus.ringing,
          'active' || 'offhook' => CallStatus.active,
          _ => CallStatus.idle,
        };
        return NativeCallEvent(status: status, caller: caller);
      }
      return const NativeCallEvent(status: CallStatus.idle);
    }).handleError((Object error) {
      debugPrint('[CallService] Event stream error: $error');
    });
    return _callEventStream!;
  }

  Future<bool> hasPhonePermission() async {
    try {
      return await _methodChannel.invokeMethod<bool>('hasPhonePermission') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPhonePermission() async {
    try {
      return await _methodChannel
              .invokeMethod<bool>('requestPhonePermission') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> answerCall() async {
    try {
      return await _methodChannel.invokeMethod<bool>('answerCall') ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[CallService] answerCall error: $e');
      return false;
    }
  }

  Future<bool> rejectOrEndCall() async {
    try {
      return await _methodChannel.invokeMethod<bool>('rejectOrEndCall') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[CallService] rejectOrEndCall error: $e');
      return false;
    }
  }

  Future<bool> setMuted(bool muted) async {
    try {
      return await _methodChannel.invokeMethod<bool>('setMuted', {
            'muted': muted,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[CallService] setMuted error: $e');
      return false;
    }
  }

  Future<bool> triggerSosCall(String phoneNumber) async {
    final trimmed = phoneNumber.trim();
    if (trimmed.isEmpty) return false;
    try {
      return await _methodChannel.invokeMethod<bool>('triggerSosCall', {
            'phoneNumber': trimmed,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      debugPrint('[CallService] triggerSosCall error: $e');
      return false;
    }
  }
}
