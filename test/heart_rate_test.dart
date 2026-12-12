import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/heart_rate/heart_rate.dart';
import 'package:mein_trainer/heart_rate/heart_rate_monitor.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';

import 'fake_trainer.dart';

int? parse(List<int> bytes) => parseHeartRate(Uint8List.fromList(bytes));

/// Lets searches, connections and short retry timers run.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('reads short and long heart rate values', () {
    expect(parse([0x00, 72]), 72);
    expect(parse([0x01, 0x2c, 0x01]), 300);
    expect(parse([0x06, 140, 1, 2]), 140);
  });

  test('has no reading off the skin or from a broken packet', () {
    expect(parse([0x04, 80]), isNull);
    expect(parse([0x00, 0]), isNull);
    expect(parse([0x01, 70]), isNull);
    expect(parse([]), isNull);
  });

  group('monitor', () {
    late FakeTrainer fake;
    late HeartRateMonitor monitor;

    setUp(() {
      fake = FakeTrainer();
      monitor = HeartRateMonitor(
        fake,
        retryAfter: const Duration(milliseconds: 5),
      );
    });

    tearDown(() => monitor.dispose());

    test('connects when the strap shows up', () async {
      await monitor.use(FakeTrainer.strap);
      await settle();
      expect(monitor.link.value, LinkState.connecting);

      fake.strapAround = true;
      await monitor.forget();
      await monitor.use(FakeTrainer.strap);
      await settle();
      fake.beat(128);

      expect(monitor.link.value, LinkState.connected);
      expect(monitor.bpm.value, 128);
    });

    test('connects again after a dropout', () async {
      fake.strapAround = true;
      await monitor.use(FakeTrainer.strap);
      await settle();
      fake.beat(128);

      fake.dropStrap();
      await settle();

      expect(fake.strapConnects, 2);
      expect(monitor.link.value, LinkState.connected);
      expect(monitor.bpm.value, isNull);
    });

    test('asking for the same strap again changes nothing', () async {
      fake.strapAround = true;
      await monitor.use(FakeTrainer.strap);
      await monitor.use(FakeTrainer.strap);
      await settle();
      await monitor.use(FakeTrainer.strap);
      await settle();

      expect(fake.strapConnects, 1);
    });

    test('lets go when forgotten', () async {
      fake.strapAround = true;
      await monitor.use(FakeTrainer.strap);
      await settle();

      await monitor.forget();
      await settle();

      expect(fake.strapConnected, isFalse);
      expect(monitor.link.value, LinkState.disconnected);
      expect(fake.strapConnects, 1);
    });
  });
}
