import 'package:mein_trainer/rides/ride.dart';

final rideStart = DateTime.utc(2026, 12, 12, 18);

RideSample sample(
  int second, {
  int? watts = 200,
  int? rpm = 90,
  double? kmh = 36,
  double? meters,
  double slope = 2.5,
  bool afterPause = false,
  int? bpm,
}) => RideSample(
  time: rideStart.add(Duration(seconds: second)),
  powerW: watts,
  cadenceRpm: rpm,
  speedKmh: kmh,
  distanceM: meters ?? second * 10,
  slopePercent: slope,
  afterPause: afterPause,
  heartRateBpm: bpm,
);

RideSample still(int second, {double meters = 0}) =>
    sample(second, watts: 0, rpm: 0, kmh: 0, meters: meters);
