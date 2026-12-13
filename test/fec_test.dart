import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';

import 'fake_trainer.dart';

Uint8List hex(String text) => Uint8List.fromList([
  for (final byte in text.split(' ')) int.parse(byte, radix: 16),
]);

/// A trainer data message captured from a Tacx Neo 2: 90 rpm, 146 W.
final captured = hex('a4 09 4e 05 19 e7 5a b4 49 92 00 30 1d');

void main() {
  group('messages', () {
    test('reads a captured trainer message', () {
      final data = parseFecPage(FecReader().add(captured).single)!;
      expect(data.cadenceRpm, 90);
      expect(data.powerW, 146);
      expect(data.speedKmh, isNull);
    });

    test('reads speed', () {
      // 10 000 mm/s.
      final data = parseFecPage(hex('10 19 00 00 10 27 ff 24'))!;
      expect(data.speedKmh, closeTo(36, 1e-9));
    });

    test('joins split messages and skips damaged ones', () {
      final reader = FecReader();
      expect(reader.add(captured.sublist(0, 5)), isEmpty);
      expect(reader.add(captured.sublist(5)), hasLength(1));

      final damaged = Uint8List.fromList(captured)..[6] = 0;
      expect(reader.add(damaged), isEmpty);
      expect(reader.add(Uint8List.fromList([0x00, ...captured])), hasLength(1));
    });

    test('encodes a flat road and a hill', () {
      expect(
        trackResistance(gradePercent: 0),
        hex('a4 09 4f 05 33 ff ff ff ff 20 4e 50 ea'),
      );
      // -10 % is 19 000, 20 % is 22 000.
      expect(trackResistance(gradePercent: -10).sublist(9, 11), [0x38, 0x4a]);
      expect(trackResistance(gradePercent: 20).sublist(9, 11), [0xf0, 0x55]);
    });
  });

  test('encodes the rider weight and leaves the rest to the trainer', () {
    // 75 kg is 7500 steps of 10 g.
    expect(
      userConfiguration(riderKg: 75),
      hex('a4 09 4f 05 37 4c 1d ff ff ff ff 00 81'),
    );
  });

  group('a trainer without FTMS', () {
    late FakeTrainer fake;
    late TrainerController trainer;

    setUp(() {
      fake = FakeTrainer()..services = {fecService};
      trainer = TrainerController(fake);
    });

    tearDown(() => trainer.disconnect());

    test('connects, shows live numbers and takes a slope', () async {
      await trainer.connect('neo');
      expect(trainer.link.value, LinkState.connected);

      fake.broadcast([0x19, 1, 85, 0, 0, 0xc8, 0x00, 0x30]);
      expect(trainer.power.value, 200);
      expect(trainer.cadence.value, 85);

      trainer.setSlope(5);
      await Future<void>.delayed(Duration.zero);

      expect(fake.written, [
        trackResistance(gradePercent: 0),
        trackResistance(gradePercent: 5),
      ]);
      expect(trainer.problem.value, isNull);
    });

    test('tells the trainer the weight on connecting and on change', () async {
      trainer.setRiderWeight(75);
      await trainer.connect('neo');
      expect(fake.written, [
        trackResistance(gradePercent: 0),
        userConfiguration(riderKg: 75),
      ]);

      fake.written.clear();
      trainer.setRiderWeight(80);
      await Future<void>.delayed(Duration.zero);
      expect(fake.written, [userConfiguration(riderKg: 80)]);
    });

    test('holds a target power, then goes back to the slope', () async {
      // 200 W is 800 quarter watts.
      expect(targetPower(200).sublist(4, 12), [
        0x31, 0xff, 0xff, 0xff, 0xff, 0xff, 0x20, 0x03, //
      ]);
      await trainer.connect('neo');
      fake.written.clear();

      trainer.setSlope(5);
      await Future<void>.delayed(Duration.zero);
      trainer.setTargetPower(200);
      await Future<void>.delayed(Duration.zero);
      trainer.setSlope(0);
      await Future<void>.delayed(Duration.zero);

      expect(fake.written, [
        trackResistance(gradePercent: 5),
        targetPower(200),
        trackResistance(gradePercent: 0),
      ]);
    });

    test('flattens the road before letting go', () async {
      await trainer.connect('neo');
      trainer.setSlope(8);
      await Future<void>.delayed(Duration.zero);

      await trainer.disconnect();

      expect(fake.written.last, trackResistance(gradePercent: 0));
    });

    test('names the services of a device it cannot control', () async {
      fake.services = {'0000180a-0000-1000-8000-00805f9b34fb'};

      await trainer.connect('neo');

      expect(trainer.link.value, LinkState.disconnected);
      expect(trainer.problem.value, contains('cannot control this device'));
      expect(trainer.problemDetails, contains('0000180a'));
      expect(fake.connected, isFalse);
    });
  });
}
