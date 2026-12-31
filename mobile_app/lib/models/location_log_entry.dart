/// Event category recorded in the Caretaker Location & History Log (#29 / #16).
enum LocationEventType {
  periodic(label: 'Check-In'),
  sos(label: 'SOS Alert'),
  pinConnected(label: 'Pin Connected'),
  pinDisconnected(label: 'Pin Disconnected'),
  manualCheck(label: 'Manual Ping');

  final String label;
  const LocationEventType({required this.label});

  static LocationEventType fromName(String? value) {
    for (final item in values) {
      if (item.name == value) return item;
    }
    return LocationEventType.periodic;
  }
}

/// Immutable GPS/telemetry snapshot persisted locally and mappable to
/// Supabase `device_telemetry` and `sos_events` tables (#16).
class LocationLogEntry {
  final String id;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime timestamp;
  final LocationEventType eventType;
  final String statusLabel;
  final String? note;
  final String source;

  const LocationLogEntry({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    required this.timestamp,
    required this.eventType,
    required this.statusLabel,
    this.note,
    this.source = 'mock',
  });

  String get coordinatesLabel =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  String get googleMapsUrl =>
      'https://maps.google.com/?q=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

  bool get isSosEvent => eventType == LocationEventType.sos;

  bool get isPinEvent =>
      eventType == LocationEventType.pinConnected ||
      eventType == LocationEventType.pinDisconnected;

  Map<String, dynamic> toJson() => {
        'id': id,
        'latitude': latitude,
        'longitude': longitude,
        'accuracyMeters': accuracyMeters,
        'timestamp': timestamp.toIso8601String(),
        'eventType': eventType.name,
        'statusLabel': statusLabel,
        'note': note,
        'source': source,
      };

  /// Supabase `device_telemetry` update payload (#16).
  Map<String, dynamic> toDeviceTelemetryPatch({
    required String userId,
    required bool isPinConnected,
    required String inputSource,
    required int latestDistanceMm,
    required String alertLevel,
  }) =>
      {
        'user_id': userId,
        'is_pin_connected': isPinConnected,
        'input_source': inputSource,
        'latest_distance_mm': latestDistanceMm,
        'alert_level': alertLevel,
        'last_latitude': latitude,
        'last_longitude': longitude,
        'last_seen_at': timestamp.toUtc().toIso8601String(),
      };

  /// Supabase `sos_events` insert payload (#16).
  Map<String, dynamic> toSosEventInsert({
    required String userId,
    String triggerSource = 'app_button',
    String status = 'active',
  }) =>
      {
        'user_id': userId,
        'trigger_source': triggerSource,
        'latitude': latitude,
        'longitude': longitude,
        'status': status,
        'created_at': timestamp.toUtc().toIso8601String(),
      };

  factory LocationLogEntry.fromJson(Map<String, dynamic> json) {
    return LocationLogEntry(
      id: json['id']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      accuracyMeters: (json['accuracyMeters'] as num?)?.toDouble(),
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      eventType: LocationEventType.fromName(json['eventType']?.toString()),
      statusLabel: json['statusLabel']?.toString() ?? 'Normal',
      note: json['note']?.toString(),
      source: json['source']?.toString() ?? 'mock',
    );
  }
}
