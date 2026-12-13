/// A route while it is being drawn: the points, the road through them, how high
/// that is, and every change so that it can be taken back.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import '../routes/gpx.dart';
import '../routes/route_track.dart';
import 'heights.dart';
import 'road_finder.dart';

/// Metres between two places whose height is asked, more on a very long route
/// so that the service is not asked about too many.
const _sample = 100.0;
const _mostSamples = 1000;

double _metres(Place a, Place b) {
  final x = (b.lon - a.lon) * 111320 * cos(a.lat * pi / 180);
  final y = (b.lat - a.lat) * 110540;
  return sqrt(x * x + y * y);
}

double lengthOf(Iterable<List<Place>> legs) {
  var total = 0.0;
  for (final leg in legs) {
    for (var i = 1; i < leg.length; i++) {
      total += _metres(leg[i - 1], leg[i]);
    }
  }
  return total;
}

/// The places every [every] metres along [leg], and its last one.
List<(double, Place)> _samples(List<Place> leg, double every) {
  final samples = [(0.0, leg.first)];
  var along = 0.0, next = every;
  for (var i = 1; i < leg.length; i++) {
    final a = leg[i - 1], b = leg[i];
    final span = _metres(a, b);
    while (span > 0 && along + span >= next) {
      final t = (next - along) / span;
      samples.add((
        next,
        (lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t),
      ));
      next += every;
    }
    along += span;
  }
  samples.add((along, leg.last));
  return samples;
}

/// [legs] as one line with a height on every point of the road.
Future<List<RoutePoint>> withHeights(
  List<List<Place>> legs,
  HeightFinder heights,
) async {
  final every = max(_sample, lengthOf(legs) / _mostSamples);
  // Sampled leg by leg, so that legs that did not change ask for nothing new.
  final sampled = [for (final leg in legs) _samples(leg, every)];
  final high = await heights([
    for (final samples in sampled)
      for (final (_, place) in samples) place,
  ]);

  final line = <RoutePoint>[];
  var first = 0;
  for (var l = 0; l < legs.length; l++) {
    final leg = legs[l], samples = sampled[l];
    var along = 0.0, s = 1;
    for (var i = 0; i < leg.length; i++) {
      if (i > 0) along += _metres(leg[i - 1], leg[i]);
      while (s < samples.length - 1 && samples[s].$1 < along) {
        s++;
      }
      final (from, _) = samples[s - 1];
      final (to, _) = samples[s];
      final t = to == from ? 0.0 : ((along - from) / (to - from)).clamp(0, 1);
      final ele =
          high[first + s - 1] + (high[first + s] - high[first + s - 1]) * t;
      // Where one leg ends the next begins.
      if (i > 0 || l == 0) {
        line.add((lat: leg[i].lat, lon: leg[i].lon, ele: ele));
      }
    }
    first += samples.length;
  }
  return line;
}

class RouteDraft extends ChangeNotifier {
  RouteDraft({
    required this._roads,
    required this._heights,
    List<Place> points = const [],
  }) : _points = List.of(points),
       _good = List.of(points) {
    if (points.length > 1) _update();
  }

  final RoadFinder _roads;
  final HeightFinder _heights;

  List<Place> _points;

  /// The points the road shown goes through, to go back to.
  List<Place> _good;

  /// The points as they were before each change.
  final _history = <List<Place>>[];
  int _goodDepth = 0;

  List<List<Place>> _legs = const [];
  List<RoutePoint>? _line;
  RouteTrack? _track;
  bool _looking = false;
  bool _climbing = false;
  String? _problem;
  bool _disposed = false;

  List<Place> get points => _points;

  /// One stretch of road from each point to the next; behind [points] while the
  /// road is looked for.
  List<List<Place>> get legs => _legs;

  /// The road with heights, once they are known.
  List<RoutePoint>? get line => _line;

  /// [line] as it will be ridden.
  RouteTrack? get track => _track;

  /// In metres.
  double get length => lengthOf(_legs);

  /// Whether the road or its heights are still on their way.
  bool get busy => (_looking && _points.length > 1) || _climbing;

  /// What went wrong with the last change, in words for the rider.
  String? get problem => _problem;

  bool get canUndo => _history.isNotEmpty;

  bool get isLoop => _points.length > 2 && _points.first == _points.last;

  bool get canSave => !busy && _track != null && _points.length > 1;

  void add(Place place) => _change([..._points, place]);

  /// Moving the start of a round trip moves its end too.
  void move(int i, Place place) {
    final next = List.of(_points);
    if (isLoop && (i == 0 || i == next.length - 1)) {
      next.first = next.last = place;
    } else {
      next[i] = place;
    }
    _change(next);
  }

  /// A new point on the stretch [leg], to take another road.
  void insert(int leg, Place place) =>
      _change([..._points]..insert(min(leg + 1, _points.length), place));

  void delete(int i) {
    final next = List.of(_points)..removeAt(i);
    // A round trip keeps ending where it starts.
    if (isLoop && i == 0) next.last = next.first;
    if (next.length == 2 && next.first == next.last) next.removeLast();
    _change(next);
  }

  void backToStart() => _change([..._points, _points.first]);

  void reverse() => _change(_points.reversed.toList());

  void clear() => _change([]);

  void undo() {
    if (!canUndo) return;
    _points = _history.removeLast();
    _update();
  }

  /// Asks again after the road or its heights could not be had.
  void retry() {
    if (busy || _track != null || _points.length < 2) return;
    _legs.length == _points.length - 1 ? _climb() : _update();
  }

  void _change(List<Place> next) {
    _history.add(_points);
    _points = next;
    _update();
  }

  Future<void> _update() async {
    _problem = null;
    _line = null;
    _track = null;
    _climbing = false;
    if (_points.length < 2) {
      _legs = const [];
      _good = _points;
      _goodDepth = _history.length;
    }
    _notify();
    // One question at a time; the one asking asks again about later changes.
    if (_looking || _points.length < 2) return;
    _looking = true;
    while (_points.length > 1) {
      final asked = _points;
      try {
        final road = await _roads(asked);
        if (_disposed) return;
        if (!identical(asked, _points)) continue;
        _points = List.of(road.stops);
        // The ends of a round trip stay one point.
        if (asked.length > 2 && asked.first == asked.last) {
          _points.last = _points.first;
        }
        _legs = road.legs;
        _good = _points;
        _goodDepth = _history.length;
      } on RoadException catch (error) {
        if (_disposed) return;
        if (!identical(asked, _points)) continue;
        // The points go back to those the road goes through.
        _points = _good;
        _history.length = min(_goodDepth, _history.length);
        _problem = error.message;
      }
      break;
    }
    _looking = false;
    await _climb();
  }

  Future<void> _climb() async {
    if (_points.length < 2 || _legs.isEmpty) {
      _notify();
      return;
    }
    final points = _points, legs = _legs;
    bool stale() => _disposed || !identical(points, _points);
    _climbing = true;
    _notify();
    try {
      final line = await withHeights(legs, _heights);
      if (stale()) return;
      final track = RouteTrack.fromPoints(line);
      // A road of no length has nothing to ride.
      if (track.length >= 10) {
        _line = line;
        _track = track;
      }
    } catch (error) {
      debugPrint('Asking for the heights failed: $error');
      if (stale()) return;
      _problem ??= 'Could not get the heights. Is there internet?';
    }
    _climbing = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
