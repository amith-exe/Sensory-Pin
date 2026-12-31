import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/services/usb_stream_service.dart';

void main() {
  test('formats future-hardware outbound USB commands accurately', () {
    expect(UsbStreamService.formatNavCuePacket(NavDirection.left), 'NAV:L\n');
    expect(
      UsbStreamService.formatObstacleZonePacket('left', AlertLevel.danger),
      'OBS:L:DANGER',
    );
    expect(
      UsbStreamService.formatObstacleZonePacket('right', AlertLevel.caution),
      'OBS:R:CAUTION',
    );
    expect(UsbStreamService.formatCallStatePacket('ring'), 'CALL:RING');
    expect(
      UsbStreamService.formatModeSyncPacket(DisabilityType.deafBlind),
      'MODE:DB',
    );
    expect(
      UsbStreamService.formatOledStatusPacket(
        'A very long status line that exceeds 21 chars',
      ),
      'OLED:A very long status li',
    );
    expect(UsbStreamService.formatSosPacket(true), 'SOS:ON');
    expect(UsbStreamService.formatSosPacket(false), 'SOS:OFF');
  });

  test('parses BTN:* events interleaved with 6-byte JPEG frames without losing sync',
      () async {
    final usb = UsbStreamService();
    addTearDown(usb.dispose);

    final switches = <HardwareSwitchEvent>[];
    final frames = <int>[];
    usb.switchEventStream.listen(switches.add);
    usb.frameStream.listen((f) => frames.add(f.distanceMm));

    // Build fake valid 6-byte header + 1024-byte JPEG starting with 0xFF 0xD8
    const jpegLen = 1024;
    final packet = BytesBuilder();
    packet.add(utf8.encode('BTN:ACTION\n'));
    final header = ByteData(6)
      ..setUint32(0, jpegLen, Endian.little)
      ..setUint16(4, 640, Endian.little);
    packet.add(header.buffer.asUint8List());
    final jpeg = Uint8List(jpegLen);
    jpeg[0] = 0xFF;
    jpeg[1] = 0xD8;
    packet.add(jpeg);
    packet.add(utf8.encode('BTN:SOS\n'));

    usb.ingestBytesForTest(packet.toBytes());
    await Future<void>.delayed(Duration.zero);

    expect(frames, [640]);
    expect(switches.length, 2);
    expect(switches[0].button, HardwareSwitchButton.action);
    expect(switches[0].action, HardwareSwitchAction.tap);
    expect(switches[1].button, HardwareSwitchButton.navSos);
    expect(switches[1].action, HardwareSwitchAction.longPress);
  });
}
