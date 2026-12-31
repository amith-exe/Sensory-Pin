import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/location_log_entry.dart';

/// Repository contract for wearer location history (#29 / #16).
/// Swap [MockLocationLogRepository] for a Supabase-backed implementation
/// once cloud sync is explicitly enabled.
abstract class LocationLogRepository {
  Future<LocationLogEntry?> fetchLatest();
  Future<List<LocationLogEntry>> fetchHistory();
  Future<void> appendEntry(LocationLogEntry entry);
  Future<void> clearHistory();
}

/// Local-first JSON repository with realistic offline demo seed points.
class MockLocationLogRepository implements LocationLogRepository {
  final String? _customPath;
  final bool _inMemoryOnly;
  final bool _seedWhenEmpty;
  final List<LocationLogEntry> _entries = [];
  bool _loaded = false;

  MockLocationLogRepository({
    String? filePath,
    this._inMemoryOnly = false,
    this._seedWhenEmpty = true,
  }) : _customPath = filePath;

  File _resolveFile() {
    if (_customPath != null) return File(_customPath);
    return File('${Directory.systemTemp.path}/sensory_pin_location_log.json');
  }

  List<LocationLogEntry> _buildSeedEntries() {
    final now = DateTime.now();
    return [
      LocationLogEntry(
        id: 'seed-1',
        latitude: 9.93123,
        longitude: 76.26730,
        accuracyMeters: 8.5,
        timestamp: now.subtract(const Duration(minutes: 6)),
        eventType: LocationEventType.periodic,
        statusLabel: 'Normal',
        note: 'Near Main Gate walkway (Demo)',
        source: 'mock',
      ),
      LocationLogEntry(
        id: 'seed-2',
        latitude: 9.93088,
        longitude: 76.26694,
        accuracyMeters: 11.0,
        timestamp: now.subtract(const Duration(minutes: 28)),
        eventType: LocationEventType.pinConnected,
        statusLabel: 'Pin Connected',
        note: 'ESP32-S3 USB-OTG linked (Demo)',
        source: 'mock',
      ),
      LocationLogEntry(
        id: 'seed-3',
        latitude: 9.93045,
        longitude: 76.26612,
        accuracyMeters: 14.0,
        timestamp: now.subtract(const Duration(hours: 2, minutes: 10)),
        eventType: LocationEventType.sos,
        statusLabel: 'SOS Resolved',
        note: 'Test SOS alert logged (Demo)',
        source: 'mock',
      ),
      LocationLogEntry(
        id: 'seed-4',
        latitude: 9.93012,
        longitude: 76.26580,
        accuracyMeters: 9.5,
        timestamp: now.subtract(const Duration(hours: 3, minutes: 45)),
        eventType: LocationEventType.pinDisconnected,
        statusLabel: 'Standby',
        note: 'USB-OTG unplugged (Demo)',
        source: 'mock',
      ),
    ];
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    if (!_inMemoryOnly) {
      try {
        final file = _resolveFile();
        if (await file.exists()) {
          final raw = await file.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            _entries
              ..clear()
              ..addAll(
                decoded
                    .whereType<Map>()
                    .map((e) => LocationLogEntry.fromJson(
                        Map<String, dynamic>.from(e))),
              );
            _sortDesc();
            return;
          }
        }
      } catch (e) {
        debugPrint('[LocationLog] Failed reading local log: $e');
      }
    }
    if (_seedWhenEmpty && _entries.isEmpty) {
      _entries.addAll(_buildSeedEntries());
      _sortDesc();
      await _persist();
    }
  }

  void _sortDesc() {
    _entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<void> _persist() async {
    if (_inMemoryOnly) return;
    try {
      final file = _resolveFile();
      await file.parent.create(recursive: true);
      final encoded = jsonEncode(_entries.map((e) => e.toJson()).toList());
      await file.writeAsString(encoded);
    } catch (e) {
      debugPrint('[LocationLog] Failed writing local log: $e');
    }
  }

  @override
  Future<LocationLogEntry?> fetchLatest() async {
    await _ensureLoaded();
    return _entries.isEmpty ? null : _entries.first;
  }

  @override
  Future<List<LocationLogEntry>> fetchHistory() async {
    await _ensureLoaded();
    return List.unmodifiable(_entries);
  }

  @override
  Future<void> appendEntry(LocationLogEntry entry) async {
    await _ensureLoaded();
    _entries.insert(0, entry);
    _sortDesc();
    if (_entries.length > 200) {
      _entries.removeRange(200, _entries.length);
    }
    await _persist();
  }

  @override
  Future<void> clearHistory() async {
    _loaded = true;
    _entries.clear();
    await _persist();
  }
}
