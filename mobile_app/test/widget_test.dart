import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/main.dart';

void main() {
  testWidgets('SensoryPinApp boots successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const SensoryPinApp());
    expect(find.text('SENSORY-PIN'), findsOneWidget);
    expect(find.text('v1.0.0-alpha'), findsOneWidget);
  });
}
