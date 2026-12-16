/// Where on the road a rider rides: in the right lane, wide into a curve, close
/// to its inside at the sharpest point and wide again out of it.
library;

import 'dart:math';

import '../routes/route_track.dart';

/// Metres right of the middle of the road, where the road is straight.
const laneMiddle = 1.25;

/// How far the line through a curve leaves the middle of the lane.
const _swing = 0.75;

/// How sharply the road turns around [s], in radians per metre, to the right
/// when positive.
double _turning(RouteTrack track, double s) =>
    (track.heading(s + 15) - track.heading(s - 15)) / 30;

double _tanh(double x) {
  final e = exp(2 * x.clamp(-10.0, 10.0));
  return (e - 1) / (e + 1);
}

/// Metres right of the middle of the road that a rider alone rides at [s].
double ridingLine(RouteTrack track, double s) {
  // Towards the inside of the curve here, towards the outside of the one
  // before and the one coming.
  final near = (_turning(track, s - 35) + _turning(track, s + 35)) / 2;
  return laneMiddle + _swing * _tanh(40 * (_turning(track, s) - 0.75 * near));
}

/// How far a rider at [s] leans into the road's turning, in radians, to the
/// right when positive.
double ridingLean(RouteTrack track, double s) =>
    0.42 * _tanh(14 * _turning(track, s));

/// Where the rider followed rides at [s]: on the line, or out to the left of
/// whoever of [others] they are about to pass.
double passingLine(
  RouteTrack track,
  double s,
  Iterable<({double distance, double lane})> others,
) {
  final alone = ridingLine(track, s);
  var at = alone;
  for (final other in others) {
    final gap = other.distance - s;
    // Out in good time, and back in only once well past.
    final near = gap > 0 ? _ease((18 - gap) / 12) : _ease((10 + gap) / 6);
    if (near == 0) continue;
    final beside = min(alone, ridingLine(track, s) + other.lane - 1.05);
    at = min(at, alone + (beside - alone) * near);
  }
  return at;
}

double _ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}
