import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/gpx.dart';
import 'package:mein_trainer/routes/route_track.dart';

/// Points every [every] metres going [length] metres north from 45° N, rising
/// by [grade] percent.
List<RoutePoint> straight(double length, double grade, {double every = 25}) => [
  for (var s = 0.0; s <= length; s += every)
    (lat: 45 + s / 110540, lon: 6.0, ele: 700 + s * grade / 100),
];

void main() {
  test('a GPX track is read with its heights', () {
    final points = parseGpx('''
<gpx><trk><trkseg>
  <trkpt lat="45.1" lon="6.2"><ele>700.5</ele></trkpt>
  <trkpt lon="6.3" lat="45.2"><time>2026-12-13T10:00:00Z</time><ele> 720 </ele></trkpt>
  <trkpt lat="45.3" lon="6.4"></trkpt>
</trkseg></trk></gpx>''');

    expect(points, [
      (lat: 45.1, lon: 6.2, ele: 700.5),
      (lat: 45.2, lon: 6.3, ele: 720.0),
    ]);
    expect(() => parseGpx('<gpx></gpx>'), throwsFormatException);
  });

  test('a road keeps its length, slope and direction', () {
    final track = RouteTrack.fromPoints(straight(2000, 8));

    expect(track.length, closeTo(2000, 10));
    expect(track.grade(1000), closeTo(8, 0.01));
    expect(track.grade(0), closeTo(8, 0.01));
    expect(track.elevation(0), closeTo(700, 0.01));
    expect(track.heading(1000), closeTo(0, 0.001));
    expect(track.bends, isEmpty);
  });

  test('a jump in the measured heights is smoothed away', () {
    final road = straight(2000, 6);
    final spike = road[40];
    road[40] = (lat: spike.lat, lon: spike.lon, ele: spike.ele + 15);

    final track = RouteTrack.fromPoints(road);

    for (var s = 900.0; s < 1100; s += 10) {
      expect(track.grade(s), inInclusiveRange(2, 10));
    }
  });

  test('a turn back on itself is a hairpin', () {
    // North for 500 m, then back south 30 m further east.
    final up = straight(500, 5, every: 10);
    final wide = 111320 * cos(45 * pi / 180);
    final track = RouteTrack.fromPoints([
      ...up,
      for (final (i, p) in up.reversed.indexed)
        (lat: p.lat, lon: 6 + 30 / wide, ele: 725 + i * 0.5),
    ]);

    expect(track.bends, hasLength(1));
    expect(track.bends.single, closeTo(515, 40));
  });
}
