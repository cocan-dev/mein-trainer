import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/ui/riding_line.dart';

/// Straight, then a quarter turn over 40 m, then straight again. [way] is 1
/// to the right and -1 to the left.
RouteTrack curve(int way) {
  final headings = [
    for (var i = 0; i <= 120; i++) way * pi / 2 * ((i - 50) / 20).clamp(0, 1),
  ];
  return RouteTrack(
    spacing: 2,
    elevations: List.filled(headings.length, 0),
    headings: [for (final h in headings) h.toDouble()],
  );
}

void main() {
  test('a straight road is ridden in the middle of the right lane', () {
    final track = RouteTrack(
      spacing: 100,
      elevations: [0, 0, 0],
      headings: [0, 0, 0],
    );

    expect(ridingLine(track, 100), closeTo(laneMiddle, 0.001));
    expect(ridingLean(track, 100), closeTo(0, 0.001));
  });

  test('a right curve is entered wide and cut on the inside', () {
    final track = curve(1);

    expect(ridingLine(track, 85), lessThan(0.9));
    expect(ridingLine(track, 120), greaterThan(1.6));
    expect(ridingLine(track, 155), lessThan(0.9));
    expect(ridingLean(track, 120), greaterThan(0.1));
  });

  test('a left curve is entered from the edge and cut towards the middle', () {
    final track = curve(-1);

    expect(ridingLine(track, 85), greaterThan(1.6));
    expect(ridingLine(track, 120), lessThan(0.9));
    expect(ridingLine(track, 155), greaterThan(1.6));
    expect(ridingLean(track, 120), lessThan(-0.1));
  });

  test('a rider alone stays in the right lane and never jumps', () {
    final track = RouteTrack.demoClimb();
    var before = ridingLine(track, 0);
    for (var s = 0.5; s < track.length; s += 0.5) {
      final now = ridingLine(track, s);
      expect(now, inInclusiveRange(0.4, 2.1));
      expect((now - before).abs(), lessThan(0.12));
      before = now;
    }
  });

  test('someone in front is passed on the left', () {
    final track = RouteTrack(
      spacing: 1000,
      elevations: [0, 0],
      headings: [0, 0],
    );
    double at(double gap) =>
        passingLine(track, 500, [(distance: 500 + gap, lane: 0.0)]);

    expect(at(40), laneMiddle);
    expect(at(12), inExclusiveRange(0.2, laneMiddle));
    expect(at(3), closeTo(laneMiddle - 1.05, 0.001));
    expect(at(-2), closeTo(laneMiddle - 1.05, 0.001));
    expect(at(-30), laneMiddle);
  });
}
