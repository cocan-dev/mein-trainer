import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ftms/ftms.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';

import 'fake_trainer.dart';

void main() {
  late FakeTrainer fake;
  late DateTime now;
  late TrainerController trainer;

  setUp(() {
    fake = FakeTrainer();
    now = DateTime(2026);
    trainer = TrainerController(fake, now: () => now);
  });

  tearDown(() => trainer.disconnect());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  void rideFor(Duration time, {double kmh = 36}) {
    now = now.add(time);
    fake.ride(kmh: kmh, rpm: 90, watts: 200);
  }

  test('takes control and starts on a flat road', () async {
    await trainer.connect('neo');

    expect(trainer.link.value, LinkState.connected);
    expect(fake.written.map((c) => c.first), [
      Command.requestControlOp,
      Command.startOp,
      Command.simulationOp,
    ]);
    expect(fake.sentGrades, [0]);
  });

  test('reports a refusal to give control', () async {
    fake.answers.add(0x05);

    await trainer.connect('neo');

    expect(trainer.link.value, LinkState.disconnected);
    expect(trainer.problem.value, contains('refused control'));
    expect(fake.connected, isFalse);
  });

  test('shows live numbers and adds up distance and time', () async {
    await trainer.connect('neo');

    rideFor(Duration.zero);
    for (var i = 0; i < 10; i++) {
      rideFor(const Duration(seconds: 1));
    }

    expect(trainer.power.value, 200);
    expect(trainer.cadence.value, 90);
    expect(trainer.speed.value, 36);
    expect(trainer.distanceMeters.value, closeTo(100, 0.001));
    expect(trainer.movingTime.value, const Duration(seconds: 10));
  });

  test('the time runs on between two reports and never steps back', () async {
    trainer = TrainerController(
      fake,
      now: () => now,
      clockEvery: const Duration(milliseconds: 5),
    );
    await trainer.connect('neo');
    rideFor(Duration.zero);
    rideFor(const Duration(milliseconds: 1250));
    expect(trainer.movingTime.value, const Duration(seconds: 1));

    // Eight tenths on, and no report yet: the second is already there.
    now = now.add(const Duration(milliseconds: 800));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(trainer.movingTime.value, const Duration(seconds: 2));

    // The report that follows finds it there and does not take it back.
    rideFor(const Duration(milliseconds: 450));
    expect(trainer.movingTime.value, const Duration(seconds: 2));

    // Paused, the time stands still.
    trainer.paused.value = true;
    now = now.add(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(trainer.movingTime.value, const Duration(seconds: 2));
  });

  test('does not count standing still or dropouts', () async {
    await trainer.connect('neo');

    rideFor(Duration.zero, kmh: 0);
    rideFor(const Duration(seconds: 1), kmh: 0);
    rideFor(const Duration(seconds: 1));
    rideFor(const Duration(seconds: 30));

    expect(trainer.distanceMeters.value, 0);
    expect(trainer.movingTime.value, Duration.zero);
  });

  test('sends only the newest of several quick slope changes', () async {
    await trainer.connect('neo');

    trainer
      ..changeSlope(0.5)
      ..changeSlope(0.5)
      ..changeSlope(0.5);
    await settle();

    expect(fake.sentGrades, [0, 1.5]);
  });

  test('keeps the slope inside the limits', () async {
    await trainer.connect('neo');

    trainer.setSlope(80);
    expect(trainer.slope.value, TrainerController.maxSlope);
    trainer.setSlope(-80);
    expect(trainer.slope.value, TrainerController.minSlope);
  });

  test('takes control back after losing it', () async {
    await trainer.connect('neo');
    fake.written.clear();

    fake.loseControl();
    expect(trainer.problem.value, contains('lost'));
    trainer.setSlope(4);
    await settle();

    expect(fake.written.map((c) => c.first), [
      Command.requestControlOp,
      Command.startOp,
      Command.simulationOp,
    ]);
    expect(trainer.problem.value, isNull);
  });

  test('says so when the trainer rejects a slope', () async {
    await trainer.connect('neo');
    fake.answers.add(0x04);

    trainer.setSlope(3);
    await settle();

    expect(trainer.problem.value, contains('did not accept'));
  });

  test('keeps the ride after a dropout and reconnects', () async {
    await trainer.connect('neo');
    trainer.setSlope(6);
    await settle();
    rideFor(Duration.zero);
    rideFor(const Duration(seconds: 1));

    fake.drop();
    await settle();
    expect(trainer.link.value, LinkState.disconnected);
    expect(trainer.power.value, isNull);

    fake.written.clear();
    await trainer.reconnect();

    expect(trainer.link.value, LinkState.connected);
    expect(trainer.distanceMeters.value, closeTo(10, 0.001));
    expect(fake.sentGrades, [6]);
  });

  test(
    'a dropout during a command still says the connection is lost',
    () async {
      await trainer.connect('neo');
      fake.silent = true;
      trainer.setSlope(5);
      await settle();

      fake.drop();
      await settle();

      expect(trainer.problem.value, contains('lost'));
    },
  );

  // These make their own controller: its timers must run on the test's clock.
  testWidgets('a lost trainer is looked for until it answers', (tester) async {
    final trainer = TrainerController(fake);
    await trainer.connect('neo');
    fake.drop();
    await tester.pump();
    expect(trainer.reconnecting.value, isTrue);

    // Still asleep: nothing to hear from it.
    fake.connectError = StateError('no answer');
    await tester.pump(TrainerController.retryAfter);
    await tester.pump(TrainerController.retryAfter);
    expect(trainer.link.value, LinkState.disconnected);
    expect(trainer.reconnecting.value, isTrue);

    // Pedaling wakes it.
    fake.connectError = null;
    await tester.pump(TrainerController.retryAfter);
    await tester.pump();
    expect(trainer.link.value, LinkState.connected);
    expect(trainer.reconnecting.value, isFalse);
    expect(trainer.problem.value, isNull);
    await trainer.disconnect();
  });

  testWidgets('ending the ride ends the search', (tester) async {
    final trainer = TrainerController(fake);
    await trainer.connect('neo');
    fake.drop();
    await tester.pump();

    await trainer.disconnect();
    await tester.pump(TrainerController.retryAfter * 3);

    expect(trainer.reconnecting.value, isFalse);
    expect(fake.connected, isFalse);
  });

  test('ending the ride cancels a connection still being made', () async {
    final gate = Completer<void>();
    fake.connectGate = gate;
    final connecting = trainer.connect('neo');

    await trainer.disconnect();
    gate.complete();
    await connecting;

    expect(trainer.link.value, LinkState.disconnected);
    expect(trainer.problem.value, isNull);
    expect(fake.connected, isFalse);
    expect(fake.written, isEmpty);
  });

  test('says at which step connecting failed', () async {
    fake.connectError = StateError('radio gave up');

    await trainer.connect('neo');

    expect(trainer.problem.value, startsWith('Could not connect'));
    expect(trainer.problem.value, isNot(contains('radio gave up')));
    expect(trainer.problemDetails, contains('opening the Bluetooth link'));
    expect(trainer.problemDetails, contains('radio gave up'));
  });

  test('tries a second time by itself', () async {
    fake.connectFailures = 1;

    await trainer.connect('neo');

    expect(trainer.link.value, LinkState.connected);
    expect(trainer.problem.value, isNull);
    expect(fake.connectCalls, 2);
  });

  test('gives up after the second try', () async {
    fake.connectFailures = 5;

    await trainer.connect('neo');

    expect(trainer.link.value, LinkState.disconnected);
    expect(fake.connectCalls, TrainerController.tries);
  });

  test('does not try again after ending the ride', () async {
    fake.connectFailures = 1;
    final connecting = trainer.connect('neo');
    await settle();

    await trainer.disconnect();
    await connecting;

    expect(trainer.link.value, LinkState.disconnected);
    expect(fake.connectCalls, 1);
  });

  test('connects although the trainer ignores "start"', () async {
    final patient = TrainerController(
      fake,
      responseTimeout: const Duration(milliseconds: 20),
    );
    fake.unanswered.add(Command.startOp);

    await patient.connect('neo');

    expect(patient.link.value, LinkState.connected);
    expect(fake.sentGrades, [0]);
    await patient.disconnect();
  });

  test('flattens the road before letting go', () async {
    await trainer.connect('neo');
    trainer.setSlope(8);
    await settle();

    await trainer.disconnect();

    expect(fake.sentGrades.last, 0);
    expect(fake.connected, isFalse);
  });
}
