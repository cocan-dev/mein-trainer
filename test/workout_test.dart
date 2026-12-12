import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/workouts/workout.dart';
import 'package:mein_trainer/workouts/workout_runner.dart';

import 'fake_trainer.dart';

const _short = Workout('Short', '', [
  WorkoutStep('Warm up', Duration(seconds: 3), 0.5),
  WorkoutStep('Work', Duration(seconds: 100), 1.0),
  WorkoutStep('Cool down', Duration(seconds: 3), 0.4),
]);

void main() {
  late TrainerController trainer;
  late ValueNotifier<int?> heart;

  setUp(() {
    trainer = TrainerController(FakeTrainer())
      ..link.value = LinkState.connected
      ..speed.value = 25
      ..cadence.value = 90;
    heart = ValueNotifier(null);
  });

  WorkoutRunner run(Workout workout, {int? maxHeartRate}) {
    final runner = WorkoutRunner(
      workout,
      trainer,
      ftp: 200,
      heartRate: heart,
      maxHeartRate: maxHeartRate,
    )..start();
    addTearDown(runner.dispose);
    return runner;
  }

  void ride(WorkoutRunner runner, int seconds) {
    for (var i = 0; i < seconds; i++) {
      runner.tick();
    }
  }

  test('the ready-made workouts last what one would expect', () {
    expect(
      {for (final w in workouts) w.name: w.duration.inMinutes},
      {
        'Easy spin': 30,
        'Endurance': 45,
        'Sweet spot': 55,
        'Threshold': 47,
        'VO2 max': 42,
        '30/30s': 40,
      },
    );
  });

  test('moves through the steps only while the rider pedals', () {
    final runner = run(_short);
    expect(trainer.targetPower.value, 100);

    trainer.speed.value = 0;
    ride(runner, 10);
    trainer.speed.value = 25;
    trainer.paused.value = true;
    ride(runner, 10);
    expect(runner.stepLeft, const Duration(seconds: 3));

    trainer.paused.value = false;
    ride(runner, 3);
    expect(runner.step.name, 'Work');
    expect(runner.next?.name, 'Cool down');
    expect(trainer.targetPower.value, 200);
  });

  test('can be made easier or harder, and steps skipped', () {
    final runner = run(_short)..skip();

    runner.adjust(-2);
    expect((runner.effortPercent, trainer.targetPower.value), (90, 180));
    runner.adjust(20);
    expect((runner.effortPercent, trainer.targetPower.value), (130, 260));

    runner.skip();
    expect(trainer.targetPower.value, 104);
    runner.skip();
    expect(runner.done, isTrue);
    // The trainer is back on a flat road.
    expect(trainer.targetPower.value, isNull);
  });

  test('lowers the target while the heart rate stays too high', () {
    final runner = run(_short, maxHeartRate: 180)..skip();

    heart.value = 175; // over 95 % of 180
    ride(runner, 14);
    expect(trainer.targetPower.value, 200);
    ride(runner, 1);
    expect(trainer.targetPower.value, 190);
    expect(runner.easedForHeart, isTrue);
    ride(runner, 30);
    expect(trainer.targetPower.value, 180);

    heart.value = 150;
    ride(runner, 30);
    expect(trainer.targetPower.value, 180);
  });

  test('the test climbs until the rider gives up, and finds the FTP', () {
    final runner = run(rampTest, maxHeartRate: 180);
    heart.value = 179;
    expect(trainer.targetPower.value, 80);
    ride(runner, 300);
    expect(trainer.targetPower.value, 100);

    trainer.power.value = 100;
    ride(runner, 60);
    trainer.power.value = 240;
    ride(runner, 60);
    expect(runner.easedForHeart, isFalse);

    trainer.cadence.value = 30;
    ride(runner, 7);
    expect(runner.done, isFalse);
    ride(runner, 1);
    expect(runner.done, isTrue);
    // Three quarters of the best minute, 240 W.
    expect(runner.measuredFtp, 180);
  });
}
