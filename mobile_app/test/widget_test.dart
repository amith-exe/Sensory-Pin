import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sensory_pin_app/controllers/perception_controller.dart';
import 'package:sensory_pin_app/main.dart';
import 'package:sensory_pin_app/models/app_config.dart';
import 'package:sensory_pin_app/ui/screens/perception_hud_screen.dart';

void main() {
  testWidgets('SensoryPinApp boots with inline Dev Nav Haptics card', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SensoryPinApp());
    await tester.pump();

    expect(find.text('SENSORY-PIN'), findsOneWidget);
    expect(find.text('v1.0.0-alpha'), findsOneWidget);
    expect(find.text('3. SILENT MAPS NAV HAPTICS (DEV)'), findsOneWidget);
    expect(find.text('Background Maps Cue Listener'), findsOneWidget);
  });

  testWidgets(
    'Developer Nav Haptics Lab triggers directional cues and HUD banner',
    (WidgetTester tester) async {
      final controller = PerceptionController();
      await controller.setInputSource(InputSource.simulator);

      await tester.pumpWidget(
        ChangeNotifierProvider<PerceptionController>.value(
          value: controller,
          child: const MaterialApp(home: PerceptionHudScreen()),
        ),
      );
      await tester.pump();

      // Expand SimulatorControlPanel to access Developer Nav-Haptics Lab
      expect(find.text('Hardware Test Suite'), findsOneWidget);
      await tester.tap(find.text('Hardware Test Suite'));
      await tester.pump();

      expect(find.text('NAV HAPTICS LAB (DEV)'), findsOneWidget);

      // Trigger RIGHT cue directly
      await tester.ensureVisible(find.text('RIGHT'));
      await tester.tap(find.text('RIGHT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(controller.latestNavCue?.direction, NavDirection.right);
      expect(find.text('NAV:R [NO-USB]'), findsOneWidget);

      // Trigger realistic Maps notification preset
      await tester.ensureVisible(find.text('Maps: "Turn left (35 m)"'));
      await tester.tap(find.text('Maps: "Turn left (35 m)"'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('NAV:L [NO-USB]'), findsOneWidget);
      expect(find.text('Turn left onto MG Road'), findsOneWidget);
      expect(find.text('35 m'), findsOneWidget);

      controller.dispose();
    },
  );
}
