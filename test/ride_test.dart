import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/rides/ride.dart';

import 'ride_samples.dart';

void main() {
  test('drops the standing still before and after', () {
    final ride = Ride('a', [still(0), sample(1), sample(2), still(3)]);

    expect(ride.samples, hasLength(2));
    expect(ride.elapsed, const Duration(seconds: 1));
  });

  test('is empty when nobody pedaled', () {
    expect(Ride('a', [still(0), still(1)]).isEmpty, isTrue);
    expect(Ride('a', []).isEmpty, isTrue);
  });

  test('counts moving time without stops, pauses and dropouts', () {
    final ride = Ride('a', [
      sample(0),
      sample(1),
      still(2, meters: 20),
      still(3, meters: 20), // standing: not counted
      sample(4),
      sample(60, afterPause: true), // paused: not counted
      sample(61),
      sample(90), // dropout: not counted
    ]);

    // 0-1, 1-2, 60-61; 3-4 starts from standing still.
    expect(ride.movingTime, const Duration(seconds: 3));
  });

  test('averages power while moving and cadence while pedaling', () {
    final ride = Ride('a', [
      sample(0, watts: 100, rpm: 80),
      sample(1, watts: 0, rpm: 0), // coasting
      still(2),
      sample(3, watts: 200, rpm: 100),
    ]);

    expect(ride.averagePowerW, 100);
    expect(ride.maxPowerW, 200);
    expect(ride.averageCadenceRpm, 90);
    expect(ride.maxCadenceRpm, 100);
  });

  test('counts whole seconds although samples are a little early', () {
    final ride = Ride('a', [
      for (var i = 0; i <= 14; i++)
        RideSample(
          // The last tick came a millisecond early.
          time: rideStart.add(Duration(milliseconds: i * 1000 - i ~/ 14)),
          speedKmh: 12,
          distanceM: i * 3.3,
          slopePercent: 0,
        ),
    ]);

    expect(ride.movingTime, const Duration(seconds: 14));
  });
}
