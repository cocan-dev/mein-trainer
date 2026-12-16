import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/ui/peeking_goat.dart';

import 'fake_trainer.dart';

void main() {
  late TrainerController trainer;

  setUp(() => trainer = TrainerController(FakeTrainer()));

  Future<void> show(WidgetTester tester, {int? ftp = 250}) => tester.pumpWidget(
    MaterialApp(
      home: PeekingGoat(power: trainer.power, ftp: ftp),
    ),
  );

  /// Long enough for the three seconds of average to be all [watts], and for
  /// the goat to have finished coming or going.
  Future<void> ride(WidgetTester tester, int watts) async {
    trainer.power.value = watts;
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pumpAndSettle();
  }

  final goat = find.text('Oh. We’re racing.');

  testWidgets('stays away under the FTP', (tester) async {
    await show(tester);
    await ride(tester, 250);
    expect(goat, findsNothing);
  });

  testWidgets('leans in over the FTP and leaves when the rider eases off', (
    tester,
  ) async {
    await show(tester);
    await ride(tester, 300);
    expect(goat, findsOneWidget);
    await ride(tester, 180);
    expect(goat, findsNothing);
  });

  testWidgets('does not bob in and out around the FTP', (tester) async {
    await show(tester);
    await ride(tester, 245);
    expect(goat, findsNothing);
    await ride(tester, 260);
    await ride(tester, 245);
    expect(goat, findsOneWidget);
    await ride(tester, 230);
    expect(goat, findsNothing);
  });

  testWidgets('a short spike does not bring him out', (tester) async {
    await show(tester);
    await ride(tester, 200);
    trainer.power.value = 400;
    await tester.pump(const Duration(milliseconds: 250));
    trainer.power.value = 200;
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(goat, findsNothing);
  });

  testWidgets('never shows without an FTP', (tester) async {
    await show(tester, ftp: null);
    await ride(tester, 600);
    expect(goat, findsNothing);
  });
}
