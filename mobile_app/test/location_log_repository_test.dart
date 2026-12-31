import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/models/location_log_entry.dart';
import 'package:sensory_pin_app/services/location_log_repository.dart';

void main() {
  test('seeds demo entries, appends, persists JSON, and clears', () async {
    final dir = await Directory.systemTemp.createTemp('sp_loc_test_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final path = '${dir.path}${Platform.pathSeparator}loc.json';

    final repo = MockLocationLogRepository(filePath: path);
    final seeded = await repo.fetchHistory();
    expect(seeded.length, greaterThanOrEqualTo(3));

    final added = LocationLogEntry(
      id: 'custom-1',
      latitude: 10.12345,
      longitude: 76.54321,
      accuracyMeters: 5.0,
      timestamp: DateTime.now().add(const Duration(seconds: 5)),
      eventType: LocationEventType.sos,
      statusLabel: 'SOS Active',
      note: 'Unit test SOS',
      source: 'mock',
    );
    await repo.appendEntry(added);

    final reloaded = MockLocationLogRepository(filePath: path);
    final latest = await reloaded.fetchLatest();
    expect(latest?.id, 'custom-1');
    expect(latest?.isSosEvent, isTrue);

    final telemetry = latest!.toDeviceTelemetryPatch(
      userId: 'user-1',
      isPinConnected: true,
      inputSource: 'esp32_usb',
      latestDistanceMm: 420,
      alertLevel: 'danger',
    );
    expect(telemetry['last_latitude'], 10.12345);
    expect(telemetry['is_pin_connected'], isTrue);

    final sos = latest.toSosEventInsert(userId: 'user-1');
    expect(sos['trigger_source'], 'app_button');
    expect(sos['status'], 'active');

    await reloaded.clearHistory();
    expect(await reloaded.fetchHistory(), isEmpty);
  });
}
