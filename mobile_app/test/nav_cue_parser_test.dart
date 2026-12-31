import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/services/haptic_service.dart';
import 'package:sensory_pin_app/services/nav_cue_parser.dart';
import 'package:sensory_pin_app/services/usb_stream_service.dart';

void main() {
  group('NavCueParser', () {
    test('parses LEFT turn instructions and distance', () {
      final cue = NavCueParser.parse(
        title: '35 m',
        text: 'Turn left onto MG Road',
        sourcePackage: 'com.google.android.apps.maps',
      );
      expect(cue, isNotNull);
      expect(cue!.direction, NavDirection.left);
      expect(cue.distanceText, '35 m');
      expect(cue.distanceMeters, 35);
    });

    test('parses slight/keep/u-turn as LEFT or RIGHT', () {
      final slightLeft = NavCueParser.parse(
        title: '50 ft',
        text: 'Slight left toward Park St',
      );
      expect(slightLeft?.direction, NavDirection.left);
      expect(slightLeft?.distanceMeters, 15);

      final uTurn = NavCueParser.parse(
        title: '20 m',
        text: 'Make a U-turn at Brigade Rd',
      );
      expect(uTurn?.direction, NavDirection.left);

      final keepRight = NavCueParser.parse(
        title: '0.2 km',
        text: 'Keep right to stay on Walkway',
      );
      expect(keepRight?.direction, NavDirection.right);
      expect(keepRight?.distanceMeters, 200);
    });

    test('parses STRAIGHT walking instructions', () {
      final cue = NavCueParser.parse(
        title: '120 m',
        text: 'Continue straight on 5th Ave',
      );
      expect(cue, isNotNull);
      expect(cue!.direction, NavDirection.straight);
      expect(cue.distanceMeters, 120);

      final cardinal = NavCueParser.parse(
        title: '',
        text: 'Head north toward Church St',
      );
      expect(cardinal?.direction, NavDirection.straight);
    });

    test('parses ARRIVED with top priority', () {
      final cue = NavCueParser.parse(
        title: 'Arrived',
        text: 'You have arrived at your destination on the right',
      );
      expect(cue, isNotNull);
      expect(cue!.direction, NavDirection.arrived);
    });

    test('ignores non-directional Maps ETA strings with "left"', () {
      final etaOnly = NavCueParser.parse(
        title: '12 min left',
        text: 'Fastest walking route despite light traffic',
      );
      expect(etaOnly, isNull);

      final rerouting = NavCueParser.parse(
        title: 'Google Maps',
        text: 'Rerouting...',
      );
      expect(rerouting, isNull);
    });
  });

  group('UsbStreamService motor command formatting', () {
    test('formats compact NAV packets for LEFT/RIGHT/STRAIGHT/ARRIVED', () {
      expect(UsbStreamService.formatNavCuePacket(NavDirection.left), 'NAV:L\n');
      expect(UsbStreamService.formatNavCuePacket(NavDirection.right), 'NAV:R\n');
      expect(
        UsbStreamService.formatNavCuePacket(NavDirection.straight),
        'NAV:S\n',
      );
      expect(
        UsbStreamService.formatNavCuePacket(NavDirection.arrived),
        'NAV:A\n',
      );
      expect(UsbStreamService.formatNavCuePacket(NavDirection.none), isNull);
    });
  });

  group('HapticService safety priority arbitration', () {
    test('defers navigation cue briefly after LiDAR danger alert', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final haptics = HapticService();
      haptics.triggerAlert(AlertLevel.danger);

      final deferred = await haptics.triggerNavCue(NavDirection.left);
      expect(deferred, isFalse);
      expect(haptics.lastArbitrationNote, contains('Deferred LEFT'));

      final forced = await haptics.triggerNavCue(
        NavDirection.left,
        force: true,
      );
      expect(forced, isTrue);
      expect(haptics.lastArbitrationNote, contains('Fired LEFT'));
    });
  });
}
