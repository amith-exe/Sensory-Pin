import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/app_config.dart';
import '../models/location_log_entry.dart';
import 'credentials_service.dart';

/// Offline-first Supabase REST sync adapter (#16).
/// Stays completely inert (local-only) unless the user configures URL + anon key
/// AND explicitly enables cloud sync in Developer Mode (`AGENTS.md` §3).
class SupabaseSyncService {
  final CredentialsService credentials;
  final http.Client _client;
  final Duration telemetryThrottle;

  DateTime? _lastTelemetryPushAt;

  SupabaseSyncService({
    required this.credentials,
    http.Client? client,
    this.telemetryThrottle = const Duration(seconds: 4),
  }) : _client = client ?? http.Client();

  bool get isCloudSyncActive =>
      credentials.supabaseCloudEnabled && credentials.hasSupabaseConfig;

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        'apikey': credentials.supabaseAnonKey,
        'Authorization': 'Bearer ${credentials.supabaseAnonKey}',
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      };

  Uri _tableUri(String table) {
    final base = credentials.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/rest/v1/$table');
  }

  /// Sync assigned wearer profile to `public.assigned_users`.
  /// Returns `false` safely when cloud sync is disabled or offline.
  Future<bool> syncProfile({
    required UserProfileConfig profile,
    required String caretakerId,
    String? userId,
  }) async {
    if (!isCloudSyncActive) return false;
    try {
      final payload = {
        if (userId != null && userId.isNotEmpty) 'id': userId,
        'caretaker_id': caretakerId,
        'user_email': profile.userEmail.trim().toLowerCase(),
        'user_name': profile.wearerName,
        'disability_type': profile.disabilityType.storageValue,
        'active_profile': profile.activeProfile.name == 'deafBlind'
            ? 'deaf_blind'
            : 'navigation',
        'alert_preset': profile.alertPreset.name,
        'danger_threshold_cm': profile.dangerThresholdCm,
        'caution_threshold_cm': profile.cautionThresholdCm,
        'haptics_enabled': profile.hapticsEnabled,
        'vibration_strength': profile.vibrationStrength,
        'visual_alerts_enabled': profile.visualAlertsEnabled,
        'tts_enabled': profile.effectiveTtsEnabled,
        'tts_speech_rate': profile.ttsSpeechRate,
        'location_sharing_enabled': profile.locationSharingEnabled,
        'caregiver_phone': profile.caregiverPhone,
        'pair_id': profile.pairId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      final response = await _client
          .post(
            _tableUri('assigned_users'),
            headers: _headers(),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseSync] Profile sync deferred (offline): $e');
      return false;
    }
  }

  /// Push live telemetry to `public.device_telemetry` (throttled to protect battery).
  Future<bool> pushTelemetry({
    required String userId,
    required bool isPinConnected,
    required String inputSource,
    required int latestDistanceMm,
    required AlertLevel alertLevel,
    LocationLogEntry? latestLocation,
    bool force = false,
  }) async {
    if (!isCloudSyncActive) return false;
    final now = DateTime.now();
    if (!force &&
        _lastTelemetryPushAt != null &&
        now.difference(_lastTelemetryPushAt!) < telemetryThrottle) {
      return false;
    }
    _lastTelemetryPushAt = now;

    try {
      final payload = latestLocation != null
          ? latestLocation.toDeviceTelemetryPatch(
              userId: userId,
              isPinConnected: isPinConnected,
              inputSource: inputSource,
              latestDistanceMm: latestDistanceMm,
              alertLevel: alertLevel.name,
            )
          : {
              'user_id': userId,
              'is_pin_connected': isPinConnected,
              'input_source': inputSource,
              'latest_distance_mm': latestDistanceMm,
              'alert_level': alertLevel.name,
              'last_seen_at': now.toUtc().toIso8601String(),
            };
      final response = await _client
          .post(
            _tableUri('device_telemetry'),
            headers: _headers(),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 6));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseSync] Telemetry deferred (offline): $e');
      return false;
    }
  }

  /// Push emergency SOS event to `public.sos_events`.
  Future<bool> pushSosEvent({
    required String userId,
    required LocationLogEntry entry,
    String triggerSource = 'app_button',
  }) async {
    if (!isCloudSyncActive) return false;
    try {
      final response = await _client
          .post(
            _tableUri('sos_events'),
            headers: _headers(),
            body: jsonEncode(
              entry.toSosEventInsert(
                userId: userId,
                triggerSource: triggerSource,
              ),
            ),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[SupabaseSync] SOS push deferred (offline): $e');
      return false;
    }
  }

  void dispose() {
    _client.close();
  }
}
