import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/ui/average_power.dart';

import 'fake_trainer.dart';

void main() {
  test('averages the power over the last three seconds', () {
    final trainer = TrainerController(FakeTrainer());
    final average = AveragePower(trainer.power);
    addTearDown(average.dispose);

    trainer.power.value = 100;
    for (var i = 0; i < 12; i++) {
      average.tick();
    }
    trainer.power.value = 220;
    for (var i = 0; i < 6; i++) {
      average.tick();
    }
    expect(average.value, 160);

    trainer.power.value = null;
    average.tick();
    expect(average.value, isNull);
  });
}
