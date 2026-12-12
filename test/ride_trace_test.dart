import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/ui/ride_trace.dart';

import 'fake_trainer.dart';

void main() {
  late TrainerController trainer;
  late RideTrace trace;

  setUp(() {
    trainer = TrainerController(FakeTrainer());
    trace = RideTrace(trainer);
  });

  tearDown(() => trace.dispose());

  test('lays down road only while riding', () {
    trainer.slope.value = 6;
    trace.tick();
    expect(trace.road.last, 0);

    trainer.speed.value = 20;
    trace.tick();
    expect(trace.road.last, 6);

    trainer.paused.value = true;
    trainer.slope.value = 8;
    trace.tick();
    expect(trace.road.last, 6);
    expect(trace.road, hasLength(RideTrace.length));
  });

  test('averages the power over the last three seconds', () {
    trainer.power.value = 100;
    for (var i = 0; i < 12; i++) {
      trace.tick();
    }
    trainer.power.value = 220;
    for (var i = 0; i < 6; i++) {
      trace.tick();
    }
    expect(trace.averagePower.value, 160);

    trainer.power.value = null;
    trace.tick();
    expect(trace.averagePower.value, isNull);
  });
}
