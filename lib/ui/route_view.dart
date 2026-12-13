import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';

/// Where the riders are, told to the view every frame.
class RideMotion extends ChangeNotifier {
  /// Metres along the route.
  double distance = 0;

  /// The turn of the pedals, in radians.
  double pedals = 0;

  /// How far the best ride is in front, in metres; behind if negative.
  double ghostAhead = 0;

  void move({
    required double distance,
    required double pedals,
    double? ghostAhead,
  }) {
    this.distance = distance;
    this.pedals = pedals;
    this.ghostAhead = ghostAhead ?? this.ghostAhead;
    notifyListeners();
  }
}

/// The road ahead seen from behind the rider, bending and climbing as the route
/// does. Everything is flat shapes, and the ground and road go to the graphics
/// chip in one call, so that it stays cheap on a phone.
class RouteViewPainter extends CustomPainter {
  RouteViewPainter({
    required this.track,
    required this.motion,
    this.scenery = 1,
    this.topInset = 0,
  }) : super(repaint: motion);

  final RouteTrack track;
  final RideMotion motion;

  /// How thickly trees and rocks stand; 1 is normal.
  final int scenery;

  /// Room taken at the top by panels, which the small map stays clear of.
  final double topInset;

  /// Metres the eye is behind the rider and above the road.
  static const _back = 6.8;
  static const _eye = 2.6;

  /// Slopes are drawn steeper than they are, to be felt.
  static const _exaggeration = 2.0;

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
  final _objects = _Triangles(12000);
  final _signs = <int, TextPainter>{};
  _RouteMap? _map;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final d = motion.distance;
    final horizon = h * 0.36;
    // Sideways, the road keeps the proportions of an upright screen.
    final focal = min(h * 0.72, w * 1.6);
    final here = track.heading(d);
    final base = track.elevation(d);
    final high = d > track.length * 0.7;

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
      final rise = (track.elevation(s) - base) * _exaggeration;
      _distance[count] = s;
      _scale[count] = focal / z;
      _x[count] = w / 2 + aside * focal / z;
      _y[count] = horizon - (rise - _eye) * focal / z;
      count++;
      z *= _growth;
    }

    final top = _layLand(w, h, count, high, focal);
    _paintSky(canvas, w, top, horizon, here, high);
    _land.paint(canvas);
    _standScenery(count);
    _objects.paint(canvas);
    _paintSigns(canvas, count);
    _paintRiders(canvas, size, count, horizon, focal, here);
    _paintMap(canvas, w);
  }

  /// Lays ground and road from the rider outwards, so that nothing is painted
  /// twice and a crest hides what is behind it. Returns how high it reaches.
  ///
  /// The colored bands and the dashes are cut where they lie on the road, not
  /// where the stretches happen to end, so they slide past rather than jump.
  double _layLand(double w, double h, int count, bool high, double focal) {
    var top = h;
    for (var i = 0; i < count - 1; i++) {
      _hiddenBelow[i] = top;
      if (_y[i + 1] >= top) continue;
      final from = _distance[i];
      final to = _distance[i + 1];
      final edge = _edge(track.grade(from));

      var s = from;
      while (s < to) {
        final band = (s / 10).floor();
        final end = min(to, (band + 1) * 10.0);
        final stripe = band.isOdd;
        _span(i, s, end, top, focal, (xa, ya, a, xb, yb, b) {
          _land.quad(
            0,
            yb,
            w,
            yb,
            w,
            ya,
            0,
            ya,
            high
                ? (stripe ? 0xff6e7259 : 0xff676b52)
                : (stripe ? 0xff557838 : 0xff4c6b3c),
          );
          _strip(xa, ya, a, xb, yb, b, 2.65, edge);
          _strip(xa, ya, a, xb, yb, b, 2.4, stripe ? 0xff3a3d4c : 0xff353846);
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

  static int _edge(double grade) => grade >= 11
      ? 0xffc9342b
      : grade >= 9
      ? 0xfff0622f
      : grade >= 6
      ? 0xfff59a3c
      : 0xfff5d042;

  void _paintSky(
    Canvas canvas,
    double w,
    double top,
    double horizon,
    double here,
    bool high,
  ) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, top + 1),
      Paint()..color = const Color(0xff7fa6cf),
    );
    void ridge(Color color, double foot, double tall, double pace, int seed) {
      final gap = w / 4;
      final shift = -here * pace;
      final first = (-shift / gap).floor() - 1;
      final path = Path()..moveTo(-gap * 2, top + 1);
      for (var i = first; i < first + 8; i++) {
        path.lineTo(
          i * gap + shift,
          horizon * foot - _random(i + seed) * horizon * tall,
        );
      }
      path
        ..lineTo(w + gap * 2, top + 1)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    ridge(const Color(0xff8d86a0), 0.86, 0.55, 90, 3);
    ridge(Color(high ? 0xff6d6a66 : 0xff4f7048), 1.02, 0.3, 180, 11);
  }

  /// A number from 0 to 1 that is the same every time for the same [n].
  static double _random(int n) {
    final v = sin(n * 127.1) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Trees, houses and rocks, the farthest first.
  void _standScenery(int count) {
    final every = 11.0 / scenery;
    for (var i = count - 2; i >= 0; i--) {
      final from = _distance[i];
      final to = _distance[i + 1];
      for (var n = (to / every).ceil() - 1; n * every >= from; n--) {
        if (n * every >= to || n < 0 || _random(n) < 0.25) continue;
        final part = (n * every - from) / (to - from);
        final y = _y[i] + (_y[i + 1] - _y[i]) * part;
        if (y > _hiddenBelow[i] + 1) continue;
        final scale = _scale[i] + (_scale[i + 1] - _scale[i]) * part;
        final side = _random(n + 5) < 0.5 ? -1 : 1;
        final out = 4.5 + _random(n + 9) * 14;
        final x = _x[i] + (_x[i + 1] - _x[i]) * part + side * out * scale;
        final u = scale * 0.8;
        if (n * every > track.length * 0.7) {
          _rock(x, y, u);
        } else if (_random(n + 2) < 0.04) {
          _house(x, y, u);
        } else {
          _tree(x, y, u);
        }
      }
    }
  }

  void _tree(double x, double y, double u) {
    _objects
      ..quad(
        x - u * 0.18,
        y,
        x - u * 0.18,
        y - u,
        x + u * 0.18,
        y - u,
        x + u * 0.18,
        y,
        0xff4a3526,
      )
      ..triangle(
        x - u * 1.6,
        y - u * 0.8,
        x,
        y - u * 3.6,
        x + u * 1.6,
        y - u * 0.8,
        0xff24462a,
      )
      ..triangle(
        x - u * 1.2,
        y - u * 2.2,
        x,
        y - u * 5,
        x + u * 1.2,
        y - u * 2.2,
        0xff2c5433,
      );
  }

  void _house(double x, double y, double u) {
    _objects
      ..quad(
        x - u * 2.5,
        y,
        x - u * 2.5,
        y - u * 3,
        x + u * 2.5,
        y - u * 3,
        x + u * 2.5,
        y,
        0xffe8ddd0,
      )
      ..triangle(
        x - u * 3,
        y - u * 3,
        x,
        y - u * 5,
        x + u * 3,
        y - u * 3,
        0xff8c3f2e,
      );
  }

  void _rock(double x, double y, double u) {
    _objects
      ..triangle(x - u * 2, y, x - u, y - u * 1.8, x + u * 1.8, y, 0xffa8a296)
      ..triangle(
        x - u,
        y - u * 1.8,
        x + u * 0.4,
        y - u * 1.2,
        x - u * 0.3,
        y,
        0xffcbc5b6,
      );
  }

  /// A sign by the road at each hairpin, counted down to the top.
  void _paintSigns(Canvas canvas, int count) {
    for (var b = track.bends.length - 1; b >= 0; b--) {
      final at = track.bends[b];
      if (at <= _distance[0] || at >= _distance[count - 1]) continue;
      var i = 0;
      while (_distance[i + 1] < at) {
        i++;
      }
      final part = (at - _distance[i]) / (_distance[i + 1] - _distance[i]);
      final y = _y[i] + (_y[i + 1] - _y[i]) * part;
      if (y > _hiddenBelow[i] + 1) continue;
      final scale = _scale[i] + (_scale[i + 1] - _scale[i]) * part;
      final x = _x[i] + (_x[i + 1] - _x[i]) * part - 4.2 * scale;
      canvas.drawLine(
        Offset(x, y),
        Offset(x, y - scale * 2),
        Paint()
          ..color = const Color(0xffdddddd)
          ..strokeWidth = scale * 0.12,
      );
      canvas.drawRect(
        Rect.fromLTWH(x - scale * 1.5, y - scale * 3, scale * 3, scale * 1.2),
        Paint()..color = Colors.white,
      );
      // Laid out once per sign, then only stretched.
      final text = _signs.putIfAbsent(
        b,
        () => TextPainter(
          text: TextSpan(
            text: 'bend ${track.bends.length - b}',
            style: const TextStyle(
              fontFamily: 'Outfit',
              fontSize: 40,
              fontWeight: FontWeight.w600,
              color: Color(0xff11132a),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
      );
      canvas
        ..save()
        ..translate(x, y - scale * 2.4)
        ..scale(scale * 0.75 / 40);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      canvas.restore();
    }
  }

  void _paintRiders(
    Canvas canvas,
    Size size,
    int count,
    double horizon,
    double focal,
    double here,
  ) {
    final d = motion.distance;
    final ghost = d + motion.ghostAhead;
    if (motion.ghostAhead > 3 && ghost < _distance[count - 1]) {
      var i = 0;
      while (_distance[i + 1] < ghost) {
        i++;
      }
      final part = (ghost - _distance[i]) / (_distance[i + 1] - _distance[i]);
      final y = _y[i] + (_y[i + 1] - _y[i]) * part;
      if (y <= _hiddenBelow[i] + 1) {
        final scale = _scale[i] + (_scale[i + 1] - _scale[i]) * part;
        final x = _x[i] + (_x[i + 1] - _x[i]) * part - 1.2 * scale;
        _cyclist(
          canvas,
          Offset(x, y),
          1.75 * scale,
          motion.pedals * 0.95,
          0,
          const Color(0x99ffffff),
          faded: true,
        );
      }
    }

    final bend = (track.heading(d + 30) - here).clamp(-1.0, 1.0);
    final sway = track.grade(d) >= 11 ? 0.05 : 0.012;
    _cyclist(
      canvas,
      Offset(size.width / 2, horizon + _eye * focal / _back),
      1.75 * focal / _back,
      motion.pedals,
      bend * 0.22 + sin(motion.pedals) * sway,
      const Color(0xff1d9e75),
    );
  }

  /// A rider seen from behind, [height] tall, standing on [foot].
  void _cyclist(
    Canvas canvas,
    Offset foot,
    double height,
    double turn,
    double lean,
    Color jersey, {
    bool faded = false,
  }) {
    final u = height;
    Color tint(int argb) =>
        faded ? Color(argb).withValues(alpha: 0.45) : Color(argb);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void limb(Color color, double width, Offset a, Offset b) => canvas.drawLine(
      a * u,
      b * u,
      line
        ..color = color
        ..strokeWidth = width * u,
    );
    void shape(Color color, List<Offset> corners) => canvas.drawPath(
      Path()..addPolygon([for (final c in corners) c * u], true),
      fill..color = color,
    );
    void oval(Color color, double x, double y, double rx, double ry) =>
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x * u, y * u),
            width: rx * 2 * u,
            height: ry * 2 * u,
          ),
          fill..color = color,
        );

    final skin = tint(0xffc98a64);
    const shorts = Color(0xff161a33);
    final dark = faded ? shorts.withValues(alpha: 0.45) : shorts;

    canvas
      ..save()
      ..translate(foot.dx, foot.dy);
    oval(const Color(0x55000000), 0, 0, 0.2, 0.035);
    canvas.rotate(lean);
    oval(tint(0xff14141c), 0, -0.2, 0.038, 0.2);
    for (final side in const [-1, 1]) {
      final angle = turn + (side > 0 ? pi : 0);
      final pedal = Offset(side * 0.085, -0.17 - sin(angle) * 0.085);
      final hip = Offset(side * 0.065, -0.5);
      final knee = Offset(
        side * 0.12,
        (hip.dy + pedal.dy) / 2 - 0.02 - max(0, sin(angle)) * 0.05,
      );
      limb(skin, 0.055, knee, pedal);
      limb(dark, 0.085, hip, knee);
      limb(tint(0xffffffff), 0.05, pedal, pedal + const Offset(0, 0.015));
      limb(skin, 0.045, Offset(side * 0.17, -0.66), Offset(side * 0.19, -0.6));
      limb(
        jersey,
        0.065,
        Offset(side * 0.14, -0.76),
        Offset(side * 0.17, -0.66),
      );
    }
    limb(
      tint(0xff14141c),
      0.025,
      const Offset(-0.2, -0.59),
      const Offset(0.2, -0.59),
    );
    shape(dark, const [
      Offset(-0.1, -0.54),
      Offset(0.1, -0.54),
      Offset(0.06, -0.45),
      Offset(-0.06, -0.45),
    ]);
    shape(jersey, const [
      Offset(-0.1, -0.53),
      Offset(0.1, -0.53),
      Offset(0.165, -0.77),
      Offset(0.09, -0.83),
      Offset(-0.09, -0.83),
      Offset(-0.165, -0.77),
    ]);
    shape(tint(0xffffffff), const [
      Offset(-0.135, -0.66),
      Offset(0.135, -0.66),
      Offset(0.145, -0.695),
      Offset(-0.145, -0.695),
    ]);
    oval(skin, 0, -0.855, 0.04, 0.035);
    oval(tint(0xfff0862f), 0, -0.915, 0.08, 0.07);
    limb(
      tint(0xff11132a),
      0.012,
      const Offset(0, -0.975),
      const Offset(0, -0.87),
    );
    canvas.restore();
  }

  /// The whole route in a corner, with a dot for the rider.
  void _paintMap(Canvas canvas, double w) {
    final map = _map ??= _RouteMap(track);
    final dot = (motion.distance / track.spacing).round();
    canvas
      ..save()
      ..translate(w - _RouteMap.size.width - 10, topInset + 10)
      ..drawRect(
        Offset.zero & _RouteMap.size,
        Paint()..color = const Color(0xe611132a),
      )
      ..drawPath(
        map.line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xff8a8fb4),
      )
      ..drawCircle(
        map.spot(dot.clamp(0, track.east.length - 1)),
        4.5,
        Paint()..color = Colors.white,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(RouteViewPainter old) =>
      old.track != track ||
      old.motion != motion ||
      old.scenery != scenery ||
      old.topInset != topInset;
}

/// The route seen from above, worked out once to fit its box.
class _RouteMap {
  _RouteMap(this.track) {
    var minX = 0.0, maxX = 0.0, minY = 0.0, maxY = 0.0;
    for (var i = 0; i < track.east.length; i++) {
      minX = min(minX, track.east[i]);
      maxX = max(maxX, track.east[i]);
      minY = min(minY, track.north[i]);
      maxY = max(maxY, track.north[i]);
    }
    _middle = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    _fit = min(
      (size.width - 16) / max(1, maxX - minX),
      (size.height - 16) / max(1, maxY - minY),
    );
    line.moveTo(spot(0).dx, spot(0).dy);
    for (var i = 8; i < track.east.length; i += 8) {
      line.lineTo(spot(i).dx, spot(i).dy);
    }
  }

  static const size = Size(92, 120);

  final RouteTrack track;
  final line = Path();
  late final Offset _middle;
  late final double _fit;

  Offset spot(int i) => Offset(
    size.width / 2 + (track.east[i] - _middle.dx) * _fit,
    size.height / 2 - (track.north[i] - _middle.dy) * _fit,
  );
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
