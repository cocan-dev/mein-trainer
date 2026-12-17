import 'dart:math';
import 'dart:ui';
import 'dart:ui' as ui show Gradient;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import '../weather/weather.dart';
import 'effort.dart';
import 'ride_art.dart';
import 'rider_art.dart';
import 'riding_line.dart';
import 'riding_pose.dart';
import 'weather_art.dart';

/// Someone else on the road.
class OtherRider {
  OtherRider(
    this.look,
    this.jersey,
    this.lane,
    this.tag, {
    this.faded = false,
    this.distance = 0,
  });

  /// The id of the drawn rider.
  final String look;
  final Color jersey;

  /// Metres to the right of the line a rider alone would take.
  final double lane;

  /// Written over the head.
  final String tag;

  /// Seen through, as a ride of another day is.
  final bool faded;
  double distance;
}

/// Where the riders are, told to the views every frame.
class RideMotion extends ChangeNotifier {
  /// Metres along the route.
  double distance = 0;

  /// Turns of the pedals.
  double pedals = 0;

  /// How the rider followed is moving, and for how many seconds it has been.
  Pose pose = Pose.rolling;
  double poseClock = 0;

  /// Turns of the others' pedals, who keep a steady leg speed while going.
  double company = 0;

  /// Seconds the view has been alive, for flags and confetti.
  double clock = 0;

  /// In km/h.
  double speed = 0;

  final others = <OtherRider>[];

  /// Whose draft zone lies on the road, in what color, and how strongly: faint
  /// while the rider followed is still coming up to it, full once inside.
  ({OtherRider of, double length, Color color, double strength})? zone;

  /// Metres into the route at which a penalty box waits for the rider.
  double? box;

  void move({
    required double distance,
    required double pedals,
    double? clock,
    double? speed,
    Pose? pose,
  }) {
    final passed = clock == null ? 0.0 : clock - this.clock;
    this.distance = distance;
    this.pedals = pedals;
    this.clock = clock ?? this.clock;
    this.speed = speed ?? this.speed;
    final next = pose ?? this.pose;
    poseClock = next == this.pose ? poseClock + passed : 0;
    this.pose = next;
    if (this.speed > 1) company += passed * 1.3;
    notifyListeners();
  }
}

/// The road ahead seen from behind the rider, bending and climbing as the route
/// does. Ground and road are flat shapes that go to the graphics chip in one
/// call, and everything else is a picture drawn once, so that it stays cheap on
/// a phone.
class RouteViewPainter extends CustomPainter {
  RouteViewPainter({
    required this.track,
    required this.motion,
    required this.art,
    required this.rider,
    required this.jersey,
    this.scenery = 1,
    this.topInset = 0,
    this.weather,
    this.horizonAt = 0.36,
    this.focalAt = 0.72,
  }) : super(repaint: motion);

  /// Where the horizon is and how near the road comes, as shares of the height.
  /// Raising both lifts the rider clear of whatever is shown at the bottom.
  final double horizonAt;
  final double focalAt;

  final RouteTrack track;
  final RideMotion motion;
  final RideArt art;

  /// The id of the rider followed, and the color they wear.
  final String rider;
  final Color jersey;

  /// How thickly trees and rocks stand; 1 is normal.
  final int scenery;

  /// Room taken at the top by panels, which the sun stays clear of.
  final double topInset;

  /// The weather at the route, or null for a fair day.
  final Weather? weather;

  /// Metres the eye is behind the rider and above the road.
  static const _back = 5.4;
  static const _eye = 2.4;

  /// Metres right of the middle of the road that the eye is at. It follows the
  /// rider only part of the way, so that they are seen to move across.
  static double _eyeAside(double line) =>
      laneMiddle * 0.75 + (line - laneMiddle) * 0.6;

  /// Slopes are drawn steeper than they are, to be felt. A climb takes more
  /// than a descent, which soon drops out of the picture.
  static const _steeper = 3.1;
  static const _deeper = 2.6;

  static double _ease(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// The slope from [from] to [to] metres into the route, in percent. Taken
  /// over a stretch, so that the camera turns gently.
  double _slopeOver(double from, double to) {
    final a = from.clamp(0.0, track.length), b = to.clamp(0.0, track.length);
    return b - a < 1
        ? 0
        : (track.elevation(b) - track.elevation(a)) / (b - a) * 100;
  }

  /// How much of a valley lies open below the road, from 0 to 1.
  double _open = 0;

  /// Where the road goes out of sight, across the screen.
  double _farX = 0;

  /// How far to each side of the road the ground reaches, [z] metres ahead
  /// and at [unit] pixels to the metre. Where a valley opens, the land ends a
  /// little beyond the verge.
  double _reach(double w, double z, double unit) {
    if (_open == 0) return w * 2;
    final cut = _open * _ease((z - 12) / 40);
    return w * 2 + (5.5 * unit + 30 - w * 2) * cut;
  }

  /// The road is cut into stretches, each longer than the one before.
  static const _first = 2.5;
  static const _growth = 1.08;
  static const _cuts = 64;

  final _distance = Float64List(_cuts);
  final _x = Float64List(_cuts);
  final _y = Float64List(_cuts);
  final _scale = Float64List(_cuts);

  /// Ground nearer than a stretch hides whatever is below this line.
  final _hiddenBelow = Float64List(_cuts);

  final _land = _Triangles(6000);
  final _glow = _Triangles(2400);
  final _sprite = Paint()..filterQuality = FilterQuality.low;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final d = motion.distance;
    // The camera looks up a climb and down a descent.
    final slope = _slopeOver(d - 15, d + 35);
    final horizon =
        h * (horizonAt + 0.08 * _ease(slope / 12) - 0.11 * _ease(-slope / 10));
    _open = _ease((-_slopeOver(d, d + 160) - 1.5) / 4.5);
    // Sideways, the road keeps the proportions of an upright screen.
    final focal = min(h * focalAt, w * 1.6);
    final here = track.heading(d);
    final base = track.elevation(d);
    final eye = _eyeAside(ridingLine(track, d));
    // How far up the climb, from 0 to 1.
    final climbed = d / track.length;

    var count = 0;
    var z = _first;
    var aside = 0.0;
    var last = _back;
    while (z < 320 && count < _cuts) {
      final s = d - _back + z;
      if (z > _back) {
        final turn = (track.heading(s) - here).clamp(-1.1, 1.1);
        aside += sin(turn) * (z - last);
        last = z;
      }
      final climb = track.elevation(s) - base;
      final rise = climb * (climb > 0 ? _steeper : _deeper);
      _distance[count] = s;
      _scale[count] = focal / z;
      _x[count] = w / 2 + (aside - eye) * focal / z;
      _y[count] = horizon - (rise - _eye) * focal / z;
      count++;
      z *= _growth;
    }

    final top = _layLand(w, h, count, climbed, focal);
    _paintSky(canvas, w, top, horizon, here, climbed, max(0, slope));
    if (_open > 0) _paintValley(canvas, size, top, horizon, here);
    _land.paint(canvas);
    _paintZone(canvas, count, focal);
    _paintRoadside(canvas, w, count, focal);
    paintHaze(canvas, weather, size, top, horizon);
    _paintSpeed(canvas, size, horizon);
    _paintRider(canvas, size, horizon, focal, eye);
    paintFalling(
      canvas,
      weather,
      size,
      across: weather?.across(here) ?? 0,
      horizon: horizon,
      clock: motion.clock,
    );
    if (d > track.length - 60) _paintConfetti(canvas, size);
  }

  /// Lays ground and road from the rider outwards, so that nothing is painted
  /// twice and a crest hides what is behind it. Returns how high it reaches.
  ///
  /// The colored bands and the dashes are cut where they lie on the road, not
  /// where the stretches happen to end, so they slide past rather than jump.
  double _layLand(double w, double h, int count, double climbed, double focal) {
    // Meadow, then bare rock, then snow.
    final (odd, even) = climbed > 0.86
        ? (0xffdfe4ee, 0xffd3d9e6)
        : climbed > 0.66
        ? (0xff77765f, 0xff6e6d58)
        : (0xff568039, 0xff4c7234);
    var top = h;
    _farX = w / 2;
    // Where the road falls away, the nearest stretch ends short of the bottom
    // of the picture; ground and road carry on down to it.
    if (count > 1 && _y[0] < h && _y[0] > _y[1]) {
      final more = (h - _y[0]) / (_y[0] - _y[1]);
      final x = _x[0] + (_x[0] - _x[1]) * more;
      final scale = _scale[0] + (_scale[0] - _scale[1]) * more;
      final near = gradeColor(track.grade(_distance[0])).toARGB32();
      _land.quad(0, h, w, h, w, _y[0], 0, _y[0], even);
      _strip(x, h, scale, _x[0], _y[0], _scale[0], 2.75, near);
      _strip(x, h, scale, _x[0], _y[0], _scale[0], 2.45, 0xff373a49);
    }
    for (var i = 0; i < count - 1; i++) {
      _hiddenBelow[i] = top;
      if (_y[i + 1] >= top) continue;
      final from = _distance[i];
      final to = _distance[i + 1];
      final edge = gradeColor(track.grade(from)).toARGB32();

      var s = from;
      while (s < to) {
        final band = (s / 10).floor();
        final end = min(to, (band + 1) * 10.0);
        final stripe = band.isOdd;
        _span(i, s, end, top, focal, (xa, ya, a, xb, yb, b) {
          final near = _reach(w, focal / a, a), far = _reach(w, focal / b, b);
          _land.quad(
            max(0, xb - far),
            yb,
            min(w, xb + far),
            yb,
            min(w, xa + near),
            ya,
            max(0, xa - near),
            ya,
            stripe ? odd : even,
          );
          _strip(xa, ya, a, xb, yb, b, 2.75, edge);
          _strip(xa, ya, a, xb, yb, b, 2.45, stripe ? 0xff3b3e4e : 0xff373a49);
        });
        s = end;
      }

      // Four metres of line, four of gap.
      for (var n = (from / 8).floor(); n * 8 + 4 < to; n++) {
        final start = max(from, n * 8 + 4.0);
        final end = min(to, n * 8 + 8.0);
        if (end <= start) continue;
        _span(i, start, end, top, focal, (xa, ya, a, xb, yb, b) {
          _strip(xa, ya, a, xb, yb, b, 0.09, 0xffe8e8ee);
        });
      }
      top = _y[i + 1];
      _farX = _x[i + 1];
    }
    return top;
  }

  /// Works out where the road from [start] to [end], inside stretch [i], falls
  /// on the screen, and leaves out what is hidden below [top].
  void _span(
    int i,
    double start,
    double end,
    double top,
    double focal,
    void Function(
      double nearX,
      double nearY,
      double near,
      double farX,
      double farY,
      double far,
    )
    lay,
  ) {
    final z = focal / _scale[i];
    final across = _scale[i] - _scale[i + 1];
    double part(double s) =>
        (_scale[i] - focal / (z + s - _distance[i])) / across;
    final a = part(start);
    final b = part(end);
    final farY = _y[i] + (_y[i + 1] - _y[i]) * b;
    if (farY >= top) return;
    var nearX = _x[i] + (_x[i + 1] - _x[i]) * a;
    var nearY = _y[i] + (_y[i + 1] - _y[i]) * a;
    var near = _scale[i] - across * a;
    final farX = _x[i] + (_x[i + 1] - _x[i]) * b;
    final far = _scale[i] - across * b;
    if (nearY > top) {
      final hidden = (nearY - top) / (nearY - farY);
      nearX += (farX - nearX) * hidden;
      near += (far - near) * hidden;
      nearY = top;
    }
    lay(nearX, nearY, near, farX, farY, far);
  }

  /// A piece of road [half] metres to each side of the middle.
  void _strip(
    double nearX,
    double nearY,
    double near,
    double farX,
    double farY,
    double far,
    double half,
    int color,
  ) => _land.quad(
    nearX - half * near,
    nearY,
    farX - half * far,
    farY,
    farX + half * far,
    farY,
    nearX + half * near,
    nearY,
    color,
  );

  /// The sky goes from morning to evening as the climb goes on, dulled or
  /// darkened by the weather.
  void _paintSky(
    Canvas canvas,
    double w,
    double top,
    double horizon,
    double here,
    double climbed,
    double uphill,
  ) {
    Color between(int a, int b, double t) => Color.lerp(Color(a), Color(b), t)!;
    final grown = 1 + 1.1 * _ease(uphill / 12);
    // With a valley open, the sky reaches down to the horizon.
    final bottom = _open > 0 ? max(top, horizon) : top;
    final late = climbed > 0.55;
    final t = (late ? (climbed - 0.55) / 0.45 : climbed / 0.55).clamp(0.0, 1.0);
    final (high, low) = skyColors(weather, (
      late
          ? between(0xff5b84c4, 0xff2c2f63, t)
          : between(0xff6fa8dc, 0xff5b84c4, t),
      late
          ? between(0xffffd9a0, 0xffff8a65, t)
          : between(0xffcfe6f5, 0xffffd9a0, t),
    ));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, bottom + 1),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon * 1.1), [
          high,
          low,
        ]),
    );
    // The sun goes down.
    final sun = Offset(
      (w * 0.72 - here * 140) % w,
      topInset + horizon * (0.25 + climbed * 0.45),
    );
    final sunColor = Color(climbed > 0.55 ? 0xffffd27a : 0xfffff6d8);
    if (weather case final weather?) {
      paintHeavens(
        canvas,
        weather,
        width: w,
        horizon: horizon,
        topInset: topInset,
        // Below the map in the corner, so that it is seen.
        sun: Offset(
          (w * 0.6 - here * 140) % w,
          topInset + horizon * (0.3 + climbed * 0.4),
        ),
        sunColor: sunColor,
        turn: here * 140,
        across: weather.across(here),
        clock: motion.clock,
      );
    } else {
      canvas.drawCircle(sun, 16, Paint()..color = sunColor);
    }

    void ridge(
      Color color,
      double foot,
      double tall,
      double pace,
      int seed, {
      bool snow = false,
    }) {
      final gap = w / 4;
      final shift = -here * pace;
      final first = (-shift / gap).floor() - 1;
      final peaks = [
        for (var i = first; i < first + 8; i++)
          Offset(
            i * gap + shift,
            horizon * foot - _random(i + seed) * horizon * tall,
          ),
      ];
      final path = Path()..moveTo(-gap * 2, bottom + 1);
      for (final p in peaks) {
        path.lineTo(p.dx, p.dy);
      }
      path
        ..lineTo(w + gap * 2, bottom + 1)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      if (!snow) return;
      final white = Paint()..color = const Color(0xfff2f4fb);
      for (var i = 1; i < peaks.length - 1; i++) {
        final p = peaks[i], a = peaks[i - 1], b = peaks[i + 1];
        if (p.dy >= a.dy || p.dy >= b.dy) continue;
        canvas.drawPath(
          Path()..addPolygon([
            p,
            Offset.lerp(p, b, 0.3)!,
            Offset(p.dx + 4, p.dy + (b.dy - p.dy) * 0.2),
            Offset(p.dx - 6, p.dy + (a.dy - p.dy) * 0.33),
            Offset.lerp(p, a, 0.3)!,
          ], true),
          white,
        );
      }
    }

    // Snowy peaks in mountain country, low hills where the road is flat.
    final mountains = track.highest - track.lowest > 300;
    ridge(
      farColor(weather, between(0xff8d97b5, 0xff6a5f86, climbed), low),
      0.9,
      (mountains ? 0.7 : 0.22) * grown,
      90,
      3,
      snow: mountains,
    );
    ridge(
      farColor(weather, between(0xff55795a, 0xff4d4a62, climbed), low),
      1.04 - 0.04 * _open,
      (mountains ? 0.34 : 0.14) * grown * (1 - _open),
      180,
      11,
    );
  }

  /// What is seen past the edge of the road on a descent: fields far below, a
  /// river, a village, and the road again on its way down.
  void _paintValley(
    Canvas canvas,
    Size size,
    double top,
    double horizon,
    double here,
  ) {
    final w = size.width, h = size.height;
    final low = skyColors(weather, (
      const Color(0xff6fa8dc),
      const Color(0xffcfe6f5),
    )).$2;
    Color far(int color) => farColor(weather, Color(color), low);
    final deep = h - horizon;
    double row(double t) => horizon + deep * t;
    // The land below slides past more slowly than the road turns.
    final turn = sin(here) * w * 0.12;
    final paint = Paint()..color = far(0xff8fae9a);
    canvas.drawRect(Rect.fromLTRB(0, horizon, w, h), paint);
    void field(int color, List<double> rows) => canvas.drawPath(
      Path()..addPolygon([
        Offset(0, row(rows[0])),
        Offset(w * 0.34 - turn, row(rows[1])),
        Offset(w * 0.7 - turn, row(rows[2])),
        Offset(w, row(rows[3])),
        Offset(w, h),
        Offset(0, h),
      ], true),
      paint..color = far(color),
    );
    field(0xff789c70, const [0.13, 0.06, 0.16, 0.08]);
    field(0xff628a4c, const [0.28, 0.2, 0.33, 0.23]);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.62 - turn, row(0.07))
        ..cubicTo(
          w * 0.2 - turn,
          row(0.17),
          w * 0.9 - turn,
          row(0.27),
          w * 0.3 - turn,
          row(0.4),
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(2, deep * 0.011)
        ..color = far(0xffb9dcea),
    );
    final house = deep * 0.022;
    for (var i = 0; i < 7; i++) {
      final x = w * 0.76 - turn + (i % 3) * house * 1.7;
      final y = row(0.14) + (i ~/ 3) * house * 1.5;
      canvas
        ..drawRect(
          Rect.fromLTWH(x, y, house, house * 0.62),
          paint..color = far(0xfff3ecdf),
        )
        ..drawPath(
          Path()..addPolygon([
            Offset(x - house * 0.18, y),
            Offset(x + house * 1.18, y),
            Offset(x + house * 0.5, y - house * 0.65),
          ], true),
          paint..color = far(0xffc9634f),
        );
    }
    // The same road again, smaller and smaller towards the horizon.
    final end = horizon + deep * 0.03;
    if (top - end < 8) return;
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i <= 40; i++) {
      final v = i / 40;
      final x =
          _farX +
          (w * 0.46 - turn - _farX) * v +
          sin(v * pi * 3) * w * 0.23 * (1 - v * 0.75) * min(1, v * 4);
      final y = top + (end - top) * pow(v, 0.8);
      final half = w * (0.022 - 0.018 * sqrt(v));
      left.add(Offset(x - half, y));
      right.add(Offset(x + half, y));
    }
    canvas.drawPath(
      Path()..addPolygon([...left, ...right.reversed], true),
      paint..color = far(0xff565a6b),
    );
  }

  /// A number from 0 to 1 that is the same every time for the same [n].
  static double _random(int n) {
    final v = sin(n * 127.1) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Where the road is [s] metres into the route, or null when out of sight.
  ({double x, double y, double unit, double z})? _spot(
    double s,
    int count,
    double focal,
  ) {
    if (s <= _distance[0] || s >= _distance[count - 1]) return null;
    var i = 0;
    while (_distance[i + 1] < s) {
      i++;
    }
    final t = (s - _distance[i]) / (_distance[i + 1] - _distance[i]);
    final y = _y[i] + (_y[i + 1] - _y[i]) * t;
    if (y > _hiddenBelow[i] + 1) return null;
    final unit = _scale[i] + (_scale[i + 1] - _scale[i]) * t;
    return (
      x: _x[i] + (_x[i + 1] - _x[i]) * t,
      y: y,
      unit: unit,
      z: focal / unit,
    );
  }

  /// Every [every] metres of the road in sight, numbered from the start.
  Iterable<(int, double)> _along(double every, int count) sync* {
    for (
      var n = (_distance[count - 1] / every).ceil() - 1;
      n >= 0 && n * every >= _distance[0];
      n--
    ) {
      yield (n, n * every);
    }
  }

  /// Everything that stands by the road or rides on it, the farthest first.
  void _paintRoadside(Canvas canvas, double size, int count, double focal) {
    final things = <(double, void Function())>[];
    final atlas = art.scenery;

    void stamp(Rect from, double x, double y, double wide, double tall) =>
        canvas.drawImageRect(
          atlas,
          from,
          Rect.fromLTWH(x - wide / 2, y - tall, wide, tall),
          _sprite,
        );

    for (final (n, s) in _along(9 / scenery, count)) {
      if (_random(n) < 0.22) continue;
      final p = _spot(s, count, focal);
      if (p == null) continue;
      final side = _random(n + 5) < 0.5 ? -1 : 1;
      final u = p.unit;
      final off = (5 + _random(n + 9) * 13) * u;
      final x = p.x + side * off;
      final ground = ((_reach(size, p.z, u) - off) / (2 * u)).clamp(0.0, 1.0);
      if (ground == 0) continue;
      // Bare rock near the top of a mountain, trees and houses elsewhere.
      final high = track.isClimb && s > track.length * 0.7;
      things.add((
        p.z,
        () {
          if (high) {
            stamp(
              rockSprite,
              x,
              p.y,
              u * ground * (2 + _random(n + 3) * 2.5),
              u * ground * (1.2 + _random(n + 4) * 1.6),
            );
          } else if (_random(n + 2) < 0.04) {
            stamp(
              houseSprite,
              x + side * 3 * u,
              p.y,
              u * ground * 6,
              u * ground * 5.2,
            );
          } else {
            stamp(
              pineSprites[n % 3],
              x,
              p.y,
              u * ground * (2.6 + _random(n + 1)),
              u * ground * (4.6 + _random(n + 1) * 2),
            );
          }
        },
      ));
    }

    // People come out where it is steep, and near the top.
    bool busy(double s) => track.grade(s) >= 9 || s > track.length - 900;
    for (final (n, s) in _along(2.6, count)) {
      if (_random(n + 31) < 0.35 || !busy(s)) continue;
      final p = _spot(s, count, focal);
      if (p == null || p.z > 150) continue;
      final side = _random(n + 32) < 0.5 ? -1 : 1;
      final x = p.x + side * (3.2 + _random(n + 33) * 1.6) * p.unit;
      final pose = (motion.clock / 0.26 + _random(n) * 4).floor() & 1;
      things.add((
        p.z,
        () => stamp(fanSprite(n % 6, pose), x, p.y, p.unit * 1.2, p.unit * 2),
      ));
    }

    // Chalk on the steep parts.
    for (final (n, s) in _along(70, count)) {
      if (track.grade(s) < 9) continue;
      final p = _spot(s, count, focal);
      if (p == null || p.z < 5) continue;
      things.add((
        p.z + 0.1,
        () => art.write(
          canvas,
          const ['ALLEZ!', 'GO GO GO', 'HOPP!', 'FORZA'][n % 4],
          Offset(p.x, p.y),
          size: 62,
          color: const Color(0x99ffffff),
          scale: p.unit / 40,
          squash: (_eye * 3.2 / p.z).clamp(0.12, 0.9),
        ),
      ));
    }

    void arch(double s, String text, int color) {
      final p = _spot(s, count, focal);
      if (p == null) return;
      things.add((
        p.z,
        () {
          final u = p.unit;
          final half = 3.3 * u, high = 4.2 * u, post = 0.35 * u;
          final beam = 0.9 * u;
          final paint = Paint()..color = Color(color);
          canvas
            ..drawRect(
              Rect.fromLTWH(p.x - half - post, p.y - high, post, high),
              paint,
            )
            ..drawRect(Rect.fromLTWH(p.x + half, p.y - high, post, high), paint)
            ..drawRect(
              Rect.fromLTWH(
                p.x - half - post,
                p.y - high - beam,
                2 * (half + post),
                beam,
              ),
              paint,
            );
          art.write(
            canvas,
            text,
            Offset(p.x, p.y - high - beam / 2),
            size: 38,
            scale: u / 60,
          );
        },
      ));
    }

    if (motion.box case final box?) arch(box, 'PENALTY BOX', 0xff2f63e6);

    final climb = track.isClimb;
    arch(
      track.length - 1000,
      climb ? '1 KM TO THE TOP' : '1 KM TO GO',
      0xffc9342b,
    );
    arch(track.length - 5, climb ? 'SUMMIT' : 'FINISH', 0xff11132a);
    for (var s = 2000.0; s < track.length - 1500; s += 3000) {
      arch(s, '${s ~/ 1000} KM', 0xff2f4fa8);
    }

    // A sign at each hairpin of a climb, counted down to the top.
    for (var b = 0; climb && b < track.bends.length; b++) {
      final p = _spot(track.bends[b], count, focal);
      if (p == null) continue;
      things.add((
        p.z,
        () {
          final u = p.unit;
          final x = p.x - 4.3 * u;
          canvas
            ..drawRect(
              Rect.fromLTWH(x - 0.06 * u, p.y - 2 * u, 0.12 * u, 2 * u),
              Paint()..color = const Color(0xffdddddd),
            )
            ..drawRect(
              Rect.fromLTWH(x - 1.5 * u, p.y - 3.1 * u, 3 * u, 1.2 * u),
              Paint()..color = Colors.white,
            );
          art.write(
            canvas,
            'bend ${track.bends.length - b}',
            Offset(x, p.y - 2.5 * u),
            size: 40,
            color: const Color(0xff11132a),
            scale: u * 0.75 / 40,
          );
        },
      ));
    }

    for (final (i, other) in motion.others.indexed) {
      final p = _spot(other.distance, count, focal);
      if (p == null || p.z < _back + 1.5) continue;
      things.add((
        p.z,
        () {
          final k = 1.95 * p.unit / riderHeight;
          final x =
              p.x + (ridingLine(track, other.distance) + other.lane) * p.unit;
          final uphill = track.grade(other.distance) >= climbingGrade;
          canvas
            ..save()
            ..translate(x, p.y)
            ..rotate(ridingLean(track, other.distance));
          art
              .rider(
                other.look,
                other.jersey,
                pose: uphill ? Pose.climbing : Pose.rolling,
              )
              .paint(
                canvas,
                Offset.zero,
                k,
                // Each pedals at its own place in the stroke.
                motion.company + i * 0.22,
                other.faded
                    ? (Paint()..color = const Color(0x80ffffff))
                    : _sprite,
              );
          canvas.restore();
          if (p.z > 90) return;
          final head = p.y - 255 * k - 9;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(x, head),
                width: art.widthOf(other.tag, 13) + 12,
                height: 19,
              ),
              const Radius.circular(5),
            ),
            Paint()..color = const Color(0xe611132a),
          );
          art.write(canvas, other.tag, Offset(x, head), size: 13);
        },
      ));
    }

    things.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, paint) in things) {
      paint();
    }
  }

  /// The stretch of the right lane behind a rider in which following is
  /// drafting: light on the road, soft at the sides, strongest at the wheel
  /// and fading backwards, with a gentle rise where the zone begins.
  void _paintZone(Canvas canvas, int count, double focal) {
    final zone = motion.zone;
    if (zone == null) return;
    final to = zone.of.distance;
    final from = to - zone.length;
    // Metres right of the middle of the road, and how much light is there.
    const across = [
      (0.0, 0.0),
      (0.5, 0.7),
      (1.25, 1.0),
      (2.0, 0.7),
      (2.5, 0.0),
    ];
    double ease(double t) {
      final x = t.clamp(0.0, 1.0);
      return x * x * (3 - 2 * x);
    }

    double along(double s) {
      final t = (s - from) / zone.length;
      final body = 0.1 + 0.9 * t * t;
      final edge = 0.4 * exp(-pow((s - from - 0.4) / 0.5, 2));
      return min(1.0, body + edge) * ease((s - from + 0.6) / 0.9);
    }

    final rgb = zone.color.toARGB32() & 0xffffff;
    int color(double light) =>
        ((light * zone.strength * 255).round().clamp(0, 255) << 24) | rgb;

    ({double x, double y, double unit, double z})? before;
    var lightBefore = 0.0;
    var s = max(from - 0.6, _distance[0] + 0.01);
    while (true) {
      final p = _spot(s, count, focal);
      final light = along(s) * ease((to - s) / 1.5);
      if (p != null && before != null) {
        for (var i = 0; i < across.length - 1; i++) {
          final (a, inA) = across[i];
          final (b, inB) = across[i + 1];
          final nearA = Offset(before.x + a * before.unit, before.y);
          final nearB = Offset(before.x + b * before.unit, before.y);
          final farA = Offset(p.x + a * p.unit, p.y);
          final farB = Offset(p.x + b * p.unit, p.y);
          _glow
            ..corner(nearA, color(lightBefore * inA))
            ..corner(farA, color(light * inA))
            ..corner(farB, color(light * inB))
            ..corner(nearA, color(lightBefore * inA))
            ..corner(farB, color(light * inB))
            ..corner(nearB, color(lightBefore * inB));
        }
      }
      before = p;
      lightBefore = light;
      if (s >= to) break;
      s = min(to, s + 0.4);
    }
    _glow.paint(canvas);
  }

  /// Lines rushing past when going fast.
  void _paintSpeed(Canvas canvas, Size size, double horizon) {
    final fast = motion.speed - 19;
    if (fast <= 0) return;
    final paint = Paint()
      ..color = Color.fromRGBO(255, 255, 255, (fast / 30).clamp(0.0, 0.4))
      ..strokeWidth = 2;
    for (var i = 0; i < 14; i++) {
      final t = (motion.clock / 0.3 + _random(i)) % 1;
      final side = i.isOdd ? 1.0 : -1.0;
      final y = horizon + (size.height - horizon) * _random(i + 40);
      final x = size.width * (0.5 + side * (0.2 + t * 0.4));
      canvas.drawLine(
        Offset(x, y),
        Offset(x + side * 30 * t, y + 14 * t),
        paint,
      );
    }
  }

  void _paintRider(
    Canvas canvas,
    Size size,
    double horizon,
    double focal,
    double eye,
  ) {
    final d = motion.distance;
    final line = passingLine(track, d, [
      for (final other in motion.others)
        if (!other.faded) (distance: other.distance, lane: other.lane),
    ]);
    final foot = Offset(
      size.width / 2 + (line - eye) * focal / _back,
      horizon + _eye * focal / _back,
    );
    final k = 1.95 * focal / _back / riderHeight;
    final lean = ridingLean(track, d);
    canvas.drawOval(
      Rect.fromCenter(center: foot, width: 80 * k, height: 16 * k),
      Paint()..color = const Color(0x66000000),
    );
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..rotate(lean);
    final pose = motion.pose;
    art.rider(rider, jersey, pose: pose, own: true).paint(
      canvas,
      Offset.zero,
      k,
      switch (pose) {
        // Coasting, the wind still moves the hair.
        Pose.tucked => motion.clock * 1.2,
        Pose.waiting ||
        Pose.looking ||
        Pose.sipping => motion.poseClock / pose.loop,
        _ => motion.pedals,
      },
      _sprite,
    );
    canvas.restore();
  }

  void _paintConfetti(Canvas canvas, Size size) {
    for (var i = 0; i < 70; i++) {
      final x = _random(i) * size.width + sin(motion.clock * 3 + i) * 12;
      final y =
          (_random(i + 9) * size.height +
              motion.clock * 120 * (1 + _random(i + 3))) %
          size.height;
      canvas.drawRect(
        Rect.fromLTWH(x, y, 5, 9),
        Paint()..color = fanColors[i % 6],
      );
    }
  }

  @override
  bool shouldRepaint(RouteViewPainter old) =>
      old.track != track ||
      old.motion != motion ||
      old.rider != rider ||
      old.jersey != jersey ||
      old.scenery != scenery ||
      old.weather != weather ||
      old.topInset != topInset;
}

/// Flat colored triangles collected and then drawn in one go, in the order
/// they were added.
class _Triangles {
  _Triangles(int corners)
    : _places = Float32List(corners * 2),
      _colors = Int32List(corners);

  final Float32List _places;
  final Int32List _colors;
  int _count = 0;

  /// One corner of a triangle whose colors differ from corner to corner.
  void corner(Offset at, int color) {
    if (_count < _colors.length) _corner(at.dx, at.dy, color);
  }

  void _corner(double x, double y, int color) {
    _places[_count * 2] = x;
    _places[_count * 2 + 1] = y;
    _colors[_count] = color;
    _count++;
  }

  void triangle(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    int color,
  ) {
    // Scenery beyond what there is room for is left out.
    if (_count + 3 > _colors.length) return;
    _corner(ax, ay, color);
    _corner(bx, by, color);
    _corner(cx, cy, color);
  }

  void quad(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    double dx,
    double dy,
    int color,
  ) {
    triangle(ax, ay, bx, by, cx, cy, color);
    triangle(ax, ay, cx, cy, dx, dy, color);
  }

  void paint(Canvas canvas) {
    if (_count == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_places, 0, _count * 2),
      colors: Int32List.sublistView(_colors, 0, _count),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
    _count = 0;
  }
}
