import 'package:flutter_test/flutter_test.dart';

import 'package:smart_lamp/main.dart';
import 'package:smart_lamp/services/lamp_ble_service.dart';

void main() {
  testWidgets('SmartLampApp renders pairing screen when unpaired', (
      WidgetTester tester,
      ) async {
    final bleService = LampBleService();
    addTearDown(bleService.dispose);

    await tester.pumpWidget(
      SmartLampApp(bleService: bleService, initiallyPaired: false),
    );

    expect(find.text('Знайти світильник'), findsOneWidget);
  });
}
