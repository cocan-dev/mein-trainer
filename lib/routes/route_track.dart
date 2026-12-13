import 'dart:math';
import 'dart:typed_data';

import 'gpx.dart';

/// A route as the ride view needs it: how high the road is, which way it points
/// and where it lies, every few metres.
class RouteTrack {
  /// [elevations] in metres and [headings] in radians clockwise from north,
  /// one of each every [spacing] metres. Headings must run on past a full turn
  /// rather than wrap round.
  RouteTrack({
    required this.spacing,
    required List<double> elevations,
    required List<double> headings,
    this.place,
  }) : assert(elevations.length == headings.length && elevations.length > 1),
       _elevations = Float64List.fromList(elevations),
       _headings = Float64List.fromList(headings),
       _ascent = Float64List(elevations.length),
       east = Float64List(elevations.length),
       north = Float64List(elevations.length) {
    for (var i = 1; i < elevations.length; i++) {
      _ascent[i] = _ascent[i - 1] + max(0, elevations[i] - elevations[i - 1]);
      east[i] = east[i - 1] + sin(headings[i]) * spacing;
      north[i] = north[i - 1] + cos(headings[i]) * spacing;
    }
    _findBends();
  }

  /// Where on earth the route starts; null for a made-up one.
  final ({double lat, double lon})? place;

  /// A real road through [points], made even: a point every ten metres, and the
  /// heights smoothed, as measured ones jump where a road is cut into a slope.
  factory RouteTrack.fromPoints(List<RoutePoint> points) {
    const spacing = 10.0;
    // Metres east and north of the start; near enough over one climb.
    final first = points.first;
    final wide = 111320 * cos(first.lat * pi / 180);
    final x = [for (final p in points) (p.lon - first.lon) * wide];
    final y = [for (final p in points) (p.lat - first.lat) * 110540];
    final along = [0.0];
    for (var i = 1; i < points.length; i++) {
      final dx = x[i] - x[i - 1], dy = y[i] - y[i - 1];
      along.add(along.last + sqrt(dx * dx + dy * dy));
    }

    final count = along.last ~/ spacing + 1;
    final east = <double>[], north = <double>[], heights = <double>[];
    var i = 1;
    for (var n = 0; n < count; n++) {
      final at = n * spacing;
      while (i < points.length - 1 && along[i] < at) {
        i++;
      }
      final span = along[i] - along[i - 1];
      final t = span == 0 ? 0.0 : (at - along[i - 1]) / span;
      double between(double a, double b) => a + (b - a) * t;
      east.add(between(x[i - 1], x[i]));
      north.add(between(y[i - 1], y[i]));
      heights.add(between(points[i - 1].ele, points[i].ele));
    }

    final headings = <double>[0];
    for (var n = 1; n < count; n++) {
      var heading = atan2(east[n] - east[n - 1], north[n] - north[n - 1]);
      // Carry on past a full turn rather than jump back.
      while (heading - headings.last > pi) {
        heading -= 2 * pi;
      }
      while (heading - headings.last < -pi) {
        heading += 2 * pi;
      }
      headings.add(heading);
    }
    headings[0] = headings[1];

    return RouteTrack(
      place: (lat: first.lat, lon: first.lon),
      spacing: spacing,
      elevations: _smoothed(_smoothed(heights, 12), 12),
      headings: _smoothed(headings, 2),
    );
  }

  /// Each value the mean of those up to [reach] to either side. Near the ends
  /// the reach shrinks evenly, so that the ends stay where they are.
  static List<double> _smoothed(List<double> values, int reach) {
    final sums = Float64List(values.length + 1);
    for (var i = 0; i < values.length; i++) {
      sums[i + 1] = sums[i] + values[i];
    }
    return [
      for (var i = 0; i < values.length; i++)
        () {
          final r = min(reach, min(i, values.length - 1 - i));
          return (sums[i + r + 1] - sums[i - r]) / (2 * r + 1);
        }(),
    ];
  }

  /// A hairpin is where the road turns most of the way round within a short
  /// stretch.
  void _findBends() {
    final half = max(1, (60 / spacing).round());
    int? from;
    for (var i = half; i <= _headings.length - half; i++) {
      final turning =
          i < _headings.length - half &&
          (_headings[i + half] - _headings[i - half]).abs() >= 2.2;
      if (turning) {
        from ??= i;
      } else if (from != null) {
        bends.add((from + i - 1) / 2 * spacing);
        from = null;
      }
    }
  }

  /// A made-up mountain climb with hairpins, for trying the ride view.
  factory RouteTrack.demoClimb() {
    const grades = [
      2, 6, 9, 10, 11, 9, 10, 8, 9, 11, 12, 9, 8, 7, //
      9, 10, 8, 6, 9, 11, 9, 8, 10, 7, 6, 9, 5, 3,
    ];
    const spacing = 5.0;
    final elevations = [0.0];
    final headings = [0.0];
    for (var i = 1; i <= grades.length * 100; i++) {
      final at = i * spacing;
      elevations.add(elevations.last + grades[(i - 1) ~/ 100] / 100 * spacing);
      // Long slants to one side and then the other, turning sharply between.
      headings.add(1.35 * (3 * sin(pi * at / 650)).clamp(-1.0, 1.0));
    }
    return RouteTrack(
      spacing: spacing,
      elevations: elevations,
      headings: headings,
    );
  }

  /// Metres between one stored point and the next.
  final double spacing;

  final Float64List _elevations;
  final Float64List _headings;
  final Float64List _ascent;

  /// Where each point lies, in metres from the start.
  final Float64List east;
  final Float64List north;

  /// Distances along the route of its hairpins.
  final bends = <double>[];

  double get length => (_elevations.length - 1) * spacing;

  late final double lowest = _elevations.reduce(min);
  late final double highest = _elevations.reduce(max);

  double _at(Float64List values, double distance) {
    final place = (distance / spacing).clamp(0.0, values.length - 1.0);
    final i = min(place.floor(), values.length - 2);
    return values[i] + (values[i + 1] - values[i]) * (place - i);
  }

  double elevation(double distance) => _at(_elevations, distance);

  /// Whether the road ends well above where it began: it has a summit.
  bool get isClimb => elevation(length) - elevation(0) > length * 0.03;

  double heading(double distance) => _at(_headings, distance);

  /// The slope under the wheels, in percent.
  double grade(double distance) {
    final from = distance.clamp(0.0, length - 10);
    return (elevation(from + 10) - elevation(from)) * 10;
  }

  /// How much climbing is left, in metres.
  double ascentLeft(double distance) => _ascent.last - _at(_ascent, distance);
}
