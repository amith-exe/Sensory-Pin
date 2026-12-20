import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class GoogleAuthResult {
  final bool success;
  final String? email;
  final String? errorMessage;

  const GoogleAuthResult({
    required this.success,
    this.email,
    this.errorMessage,
  });
}

/// Native Google Account picker bridge (`com.sensorypin.sensory_pin_app/google_auth`)
/// allowing one-tap Gmail selection alongside manual email entry.
class GoogleAuthService {
  static const MethodChannel _channel =
      MethodChannel('com.sensorypin.sensory_pin_app/google_auth');

  Future<GoogleAuthResult> signInWithGoogle() async {
    if (kIsWeb || !Platform.isAndroid) {
      return const GoogleAuthResult(
        success: false,
        errorMessage:
            'Google Account picker is only available on Android devices. Please enter your Gmail manually.',
      );
    }

    try {
      final response = await _channel.invokeMethod<dynamic>('signInWithGoogle');
      if (response is Map) {
        final status = response['status'] as String?;
        final email = (response['email'] as String?)?.trim().toLowerCase();
        final error = response['error'] as String?;
        if (status == 'ok' && email != null && email.contains('@')) {
          return GoogleAuthResult(success: true, email: email);
        }
        return GoogleAuthResult(
          success: false,
          errorMessage: error ??
              'No Google account selected. Enter your Gmail manually below.',
        );
      }
      return const GoogleAuthResult(
        success: false,
        errorMessage: 'Unable to complete Google sign-in.',
      );
    } on MissingPluginException {
      return const GoogleAuthResult(
        success: false,
        errorMessage:
            'Google Account picker unavailable in this environment. Enter Gmail manually.',
      );
    } catch (e) {
      return GoogleAuthResult(
        success: false,
        errorMessage: 'Google sign-in failed: $e',
      );
    }
  }
}
