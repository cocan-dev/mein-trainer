/// One ride up a route: where the rider is, who they chase, and how that
/// compares with their best.
library;

import 'dart:math';

import 'route_track.dart';

/// How hard a route is: flat or downhill, flat with some climbing, or long
/// climbs.
enum RouteLevel { easy, medium, hard }

/// The level of a road nobody has given one, from how much it climbs for its
/// length.
RouteLevel levelOf(RouteTrack track) {
  final perKm = track.ascentLeft(0) / (track.length / 1000);
  if (perKm < 8) return RouteLevel.easy;
  return perKm < 20 ? RouteLevel.medium : RouteLevel.hard;
}

/// A route to choose.
class NamedRoute {
  NamedRoute(this.id, this.name, this.track, {this.country, this.level});

  final String id;
  final String name;
  final RouteTrack track;

  /// Where a famous road is; null for the rider's own.
  final String? country;

  final RouteLevel? level;
}

/// How fast [watts] carry [massKg] of rider and bike up [grade] percent, in
/// metres per second.
double speedFor(double watts, double grade, double massKg) {
  final slope = atan(grade / 100);
  final pull = massKg * 9.81 * (sin(slope) + 0.004 * cos(slope));
  var low = 0.5;
  var high = 25.0;
  for (var i = 0; i < 24; i++) {
    final v = (low + high) / 2;
    // Rolling and climbing, then the air.
    if (v * pull + 0.2 * v * v * v > watts) {
      high = v;
    } else {
      low = v;
    }
  }
  return low;
}

/// A rider the app makes up, holding a steady power.
class Rival {
  Rival(this.name, this.look, this.lane, this.watts, this.distance);

  final String name;

  /// The id of the drawn rider.
  final String look;

  /// Metres to the right of the line a rider alone would take.
  final double lane;
  final double watts;
  double distance;
  bool passed = false;
}

class RouteRide {
  RouteRide(
    this.track, {
    double startAt = 0,
    this.massKg = 84,
    int? ftp,
    this.best = const [],
    List<Rival>? rivals,
  }) : _fromStart = startAt == 0,
       distance = startAt {
    final power = (ftp ?? 180).toDouble();
    this.rivals =
        rivals ??
        [
          Rival('Lea', 'w-sprinter', 0.15, power * 0.62, startAt + 30),
          Rival('Tom', 'm-rouleur', -0.1, power * 0.72, startAt + 90),
          Rival('Ana', 'w-rouleur', 0.2, power * 0.82, startAt + 200),
        ];
  }

  /// Metres between two times kept of a ride.
  static const split = 100.0;

  final RouteTrack track;

  /// Rider and bike.
  final double massKg;
  final bool _fromStart;

  /// Seconds to each [split] of the best ride so far, empty before there is
  /// one.
  final List<double> best;

  /// Seconds to each [split] of this ride.
  final splits = <double>[];

  late final List<Rival> rivals;

  /// Metres along the route.
  double distance;

  /// Seconds spent moving.
  double time = 0;

  bool get finished => distance >= track.length;

  /// Moves on by [meters] that took [seconds]. Returns news worth showing.
  String? advance(double meters, double seconds) {
    if (finished || meters <= 0) return null;
    final from = distance;
    final before = time;
    distance = min(distance + meters, track.length);
    time += seconds;
    while (_fromStart && (splits.length + 1) * split <= distance) {
      final at = (splits.length + 1) * split;
      splits.add(before + seconds * (at - from) / (distance - from));
    }

    String? news;
    for (final rival in rivals) {
      rival.distance = min(
        rival.distance + speedOf(rival) * seconds,
        track.length,
      );
      if (!rival.passed && distance > rival.distance + 1) {
        rival.passed = true;
        news = 'You passed ${rival.name}!';
      } else if (rival.passed && rival.distance > distance + 3) {
        rival.passed = false;
        news = '${rival.name} is back in front';
      }
    }
    if (finished) {
      news = 'You made it to the ${track.isClimb ? 'top' : 'finish'}!';
    }
    return news;
  }

  double speedOf(Rival rival) =>
      speedFor(rival.watts, track.grade(rival.distance), massKg);

  /// The nearest rival still in front.
  Rival? get next {
    Rival? nearest;
    for (final rival in rivals) {
      if (rival.passed) continue;
      if (nearest == null || rival.distance < nearest.distance) nearest = rival;
    }
    return nearest;
  }

  /// Where the best ride was after as long as this one; null without one.
  double? get ghost {
    if (best.isEmpty || !_fromStart) return null;
    var i = 0;
    while (i < best.length && best[i] <= time) {
      i++;
    }
    if (i == best.length) return best.length * split;
    final from = i == 0 ? 0.0 : best[i - 1];
    return (i + (time - from) / (best[i] - from)) * split;
  }

  /// Seconds behind the best ride at this place, less than zero when ahead.
  double? get behind {
    final at = distance / split;
    if (best.isEmpty || !_fromStart || at > best.length) return null;
    final i = max(0, min(at.floor(), best.length - 1));
    final from = i == 0 ? 0.0 : best[i - 1];
    return time - (from + (best[i] - from) * (at - i));
  }

  /// The times to keep from now on, or null if the old best stands. A ride
  /// takes over when it goes at least as far, and got there sooner.
  List<double>? get newBest {
    // Too short to be worth chasing.
    if (splits.length < 5 || splits.length < best.length) return null;
    if (best.isNotEmpty && splits[best.length - 1] >= best.last) return null;
    return List.of(splits);
  }
}
