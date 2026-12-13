import 'dart:math';
import 'dart:typed_data';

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
      // A hairpin is where the road crosses over from one way to the other.
      if (headings[i - 1].sign * headings[i].sign < 0) bends.add(i * spacing);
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

  double heading(double distance) => _at(_headings, distance);

  /// The slope under the wheels, in percent.
  double grade(double distance) {
    final from = distance.clamp(0.0, length - 10);
    return (elevation(from + 10) - elevation(from)) * 10;
  }

  /// How much climbing is left, in metres.
  double ascentLeft(double distance) => _ascent.last - _at(_ascent, distance);
}
