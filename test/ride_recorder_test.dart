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

  /// Enough pedaling for the ride to be kept.
  void minute() {
    for (var i = 0; i <= 60; i++) {
      second();
    }
  }

  test('throws away less than a minute of pedaling', () async {
    for (var i = 0; i < 59; i++) {
      second();
    }

    expect(await recorder.finish(), isNull);
    expect(store.samples, isEmpty);
  });

  test('starts with the first pedal stroke', () async {
    second(kmh: 0, watts: 0);
    second(kmh: 0, watts: 0);
    expect(await recorder.finish(), isNull);
    expect(store.samples, isEmpty);

    minute();
    final ride = (await recorder.finish())!;

    expect(ride.samples, hasLength(61));
    expect(ride.averagePowerW, 200);
    expect(store.samples[ride.id], hasLength(61));
  });

  test('leaves out a pause and marks where it ended', () async {
    minute();
    trainer.paused.value = true;
    second();
    second();
    trainer.paused.value = false;
    second();
    second();

    final ride = (await recorder.finish())!;

    expect(ride.samples.where((s) => s.afterPause), hasLength(1));
    expect(ride.samples[61].afterPause, isTrue);
    // Distance and time stood still during the pause.
    expect(ride.distanceM, closeTo(620, 0.001));
    expect(ride.movingTime, const Duration(seconds: 61));
  });

  test('carries on after a dropout', () async {
    minute();
    fake.drop();
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(seconds: 1));
    recorder.record();

    await trainer.reconnect();
    second();

    expect((await recorder.finish())!.samples, hasLength(62));
  });

  test('records one sample per second at most', () async {
    minute();
    recorder.record();

    expect((await recorder.finish())!.samples, hasLength(61));
  });

  test('says when the ride cannot be written', () async {
    store.failure = StateError('disk full');
    second();
    await recorder.finish();

    expect(recorder.problem.value, contains('cannot be saved'));
  });
}
