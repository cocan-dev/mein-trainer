import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/app.dart';

import 'fake_trainer.dart';

void main() {
  testWidgets('connect, ride, change slope and end the ride', (tester) async {
    final fake = FakeTrainer();
    final awake = <bool>[];
    await tester.pumpWidget(
      TrainerApp(ble: fake, keepAwake: (on) async => awake.add(on)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tacx Neo 2T 12345'));
    await tester.pumpAndSettle();
    expect(find.text('Slope ride'), findsOneWidget);

    fake.ride(kmh: 27.5, rpm: 88, watts: 231);
    await tester.pump();
    expect(find.text('231'), findsOneWidget);
    expect(find.text('88'), findsOneWidget);
    expect(find.text('27.5'), findsOneWidget);

    await tester.tap(find.byTooltip('Steeper'));
    await tester.pumpAndSettle();
    expect(find.text('0.5 %'), findsOneWidget);
    expect(fake.sentGrades.last, 0.5);

    // Silence from the trainer blanks the live numbers.
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('231'), findsNothing);

    await tester.tap(find.byTooltip('End ride'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'End ride'));
    await tester.pumpAndSettle();

    expect(find.text('Connect your trainer'), findsOneWidget);
    expect(fake.connected, isFalse);
    expect(awake, [true, false]);
  });

  for (final size in const [Size(360, 640), Size(800, 360), Size(1024, 1366)]) {
    testWidgets('ride screen fits $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TrainerApp(ble: FakeTrainer(), keepAwake: (_) async {}),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tacx Neo 2T 12345'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Slider), findsOneWidget);
    });
  }

  testWidgets('shows why Bluetooth cannot be used', (tester) async {
    final fake = FakeTrainer()..prepareProblem = 'Turn Bluetooth on.';
    await tester.pumpWidget(TrainerApp(ble: fake, keepAwake: (_) async {}));
    await tester.pumpAndSettle();

    expect(find.text('Turn Bluetooth on.'), findsOneWidget);
    expect(find.text('Search again'), findsOneWidget);
  });
}
