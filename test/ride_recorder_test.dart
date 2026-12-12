import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/rides/ride_recorder.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';

import 'fake_trainer.dart';
import 'memory_ride_store.dart';

void main() {
  late FakeTrainer fake;
  late DateTime now;
  late TrainerController trainer;
  late MemoryRideStore store;
  late RideRecorder recorder;

  setUp(() async {
    fake = FakeTrainer();
    now = DateTime.utc(2026, 12, 12, 18);
    trainer = TrainerController(fake, now: () => now);
    store = MemoryRideStore();
    recorder = RideRecorder(trainer, store);
    await trainer.connect('neo');
  });

  tearDown(() => trainer.disconnect());

  void second({double kmh = 36, int watts = 200}) {
    now = now.add(const Duration(seconds: 1));
    fake.ride(kmh: kmh, rpm: 90, watts: watts);
    recorder.record();
  }

  test('records nothing until told to', () async {
    second();
    second();

    expect(recorder.recording.value, isFalse);
    expect(store.samples, isEmpty);
    expect(await recorder.stop(), isNull);
  });

  test('starts distance and time again when recording begins', () async {
    second();
    second();
    expect(trainer.distanceMeters.value, greaterThan(0));

    recorder.start();
    expect(trainer.distanceMeters.value, 0);
    second();
    second();
    final ride = (await recorder.stop())!;

    expect(ride.saved, isFalse);
    expect(ride.samples, hasLength(2));
    expect(ride.distanceM, closeTo(20, 0.001));
    expect(store.samples[ride.id], hasLength(2));
  });

  test('gives nothing back when nobody pedaled', () async {
    recorder.start();
    second(kmh: 0, watts: 0);

    expect(await recorder.stop(), isNull);
    expect(store.samples, isEmpty);
  });

  test('can record a second ride', () async {
    recorder.start();
    second();
    final first = (await recorder.stop())!;
    recorder.start();
    second();
    second();
    final next = (await recorder.stop())!;

    expect(next.id, isNot(first.id));
    expect(next.samples, hasLength(2));
  });

  test('leaves out a pause and marks where it ended', () async {
    recorder.start();
    second();
    second();
    trainer.paused.value = true;
    second();
    second();
    trainer.paused.value = false;
    second();
    second();

    final ride = (await recorder.stop())!;

    expect(ride.samples.map((s) => s.afterPause), [false, false, true, false]);
    // Distance and time stood still during the pause.
    expect(ride.distanceM, closeTo(30, 0.001));
    expect(ride.movingTime, const Duration(seconds: 2));
  });

  test('carries on after a dropout', () async {
    recorder.start();
    second();
    fake.drop();
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(seconds: 1));
    recorder.record();

    await trainer.reconnect();
    second();

    expect((await recorder.stop())!.samples, hasLength(2));
  });

  test('records one sample per second at most', () async {
    recorder.start();
    second();
    recorder.record();

    expect((await recorder.stop())!.samples, hasLength(1));
  });

  test('says when the ride cannot be written', () async {
    store.failure = StateError('disk full');
    recorder.start();
    second();
    await recorder.stop();

    expect(recorder.problem.value, contains('cannot be saved'));
  });
}
