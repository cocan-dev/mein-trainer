import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/app.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'ride_samples.dart';

TrainerApp app(
  FakeTrainer fake, {
  MemoryRideStore? store,
  FakeExporter? exporter,
  Future<void> Function(bool)? keepAwake,
  DateTime Function()? now,
}) => TrainerApp(
  ble: fake,
  store: store ?? MemoryRideStore(),
  exporter: exporter ?? FakeExporter(),
  keepAwake: keepAwake ?? (_) async {},
  now: now ?? DateTime.now,
);

void main() {
  testWidgets('connect, ride, change slope and end the ride', (tester) async {
    final fake = FakeTrainer();
    final awake = <bool>[];
    await tester.pumpWidget(app(fake, keepAwake: (on) async => awake.add(on)));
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

    // Too short to keep, so there is no summary.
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
      await tester.pumpWidget(app(FakeTrainer()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tacx Neo 2T 12345'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Slider), findsOneWidget);
    });
  }

  testWidgets('a ride is recorded, summed up and saved', (tester) async {
    final fake = FakeTrainer();
    final store = MemoryRideStore();
    final exporter = FakeExporter();
    await tester.pumpWidget(
      app(
        fake,
        store: store,
        exporter: exporter,
        now: tester.binding.clock.now,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tacx Neo 2T 12345'));
    await tester.pumpAndSettle();

    for (var i = 0; i < 65; i++) {
      fake.ride(kmh: 30, rpm: 90, watts: 210);
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Slope ride · paused'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('End ride'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'End ride'));
    await tester.pumpAndSettle();

    expect(store.samples, hasLength(1));
    expect(store.samples.values.single.length, greaterThan(60));
    expect(find.text('Average power'), findsOneWidget);
    expect(find.text('210 W'), findsNWidgets(2));

    await tester.tap(find.text('Save FIT file'));
    await tester.pumpAndSettle();
    expect(exporter.saved.single, endsWith('.fit'));
    expect(find.textContaining('Saved ride_'), findsOneWidget);
  });

  testWidgets('past rides can be opened and deleted', (tester) async {
    final store = MemoryRideStore();
    for (var i = 0; i <= 70; i++) {
      await store.append('a', sample(i));
    }
    // Left behind by an app closed within the first minute: not listed.
    await store.append('b', sample(500));
    await tester.pumpWidget(app(FakeTrainer(), store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Past rides'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('01:10'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete ride'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(store.samples.keys, ['b']);
    expect(find.text('No rides yet.'), findsOneWidget);
  });

  testWidgets('shows why Bluetooth cannot be used', (tester) async {
    final fake = FakeTrainer()..prepareProblem = 'Turn Bluetooth on.';
    await tester.pumpWidget(app(fake));
    await tester.pumpAndSettle();

    expect(find.text('Turn Bluetooth on.'), findsOneWidget);
    expect(find.text('Search again'), findsOneWidget);
  });
}
