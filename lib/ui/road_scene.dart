import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'effort.dart';

/// The road ahead at dusk. On a climb it narrows and slips over a round
/// hilltop, on a descent it drops over an edge with a valley below, and it
/// passes by at the speed of the wheel.
class RoadScene extends StatefulWidget {
  const RoadScene({
    super.key,
    required this.slope,
    required this.speed,
    this.roadCenter = 0.5,
    this.horizonAt,
  });

  /// Where the horizon is, as a share of the height; by itself when null.
  final double? horizonAt;

  final ValueListenable<double> slope;

  /// In km/h; the road stands still without it.
  final ValueListenable<double?> speed;

  /// Where the road is, as a share of the width.
  final double roadCenter;

  @override
  State<RoadScene> createState() => _RoadSceneState();
}

class _RoadSceneState extends State<RoadScene>
    with SingleTickerProviderStateMixin {
  late final _motion = _Motion(widget.slope.value);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  bool get _moving => (widget.speed.value ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.slope.addListener(_wake);
    widget.speed.addListener(_wake);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wake();
  }

  @override
  void dispose() {
    widget.slope.removeListener(_wake);
    widget.speed.removeListener(_wake);
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  /// Draws frames only while something is in motion.
  void _wake() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker.stop();
      _motion.move(slope: widget.slope.value);
    } else if (!_ticker.isActive &&
        (_moving || _motion.slope != widget.slope.value)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final seconds = min(
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
      0.05,
    );
    _last = elapsed;
    final target = widget.slope.value;
    // The hill swells into its new shape instead of jumping.
    var slope = _motion.slope;
    slope += (target - slope) * min(1, seconds * 3.5);
    if ((target - slope).abs() < 0.02) slope = target;
    _motion.move(
      slope: slope,
      phase: (_motion.phase + seconds * (widget.speed.value ?? 0) / 45) % 1,
    );
    if (!_moving && slope == target) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Painted once; only the road is redrawn as it moves.
          RepaintBoundary(
            child: CustomPaint(
              painter: _SkyPainter(
                _motion,
                widget.roadCenter,
                widget.horizonAt,
              ),
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(
              painter: _RoadPainter(
                _motion,
                widget.roadCenter,
                widget.horizonAt,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How much of a descent a slope is, from 0 on the flat to 1.
double _descent(double slope) => (-slope / 12).clamp(0.0, 1.0);

class _Motion extends ChangeNotifier {
  _Motion(this.slope);

  /// Changes only with the slope, for what need not be redrawn as the road
  /// passes by. Looking down a descent lifts the horizon.
  late final down = ValueNotifier(_descent(slope));

  @override
  void dispose() {
    down.dispose();
    super.dispose();
  }

  /// The slope as drawn, on its way to the one set.
  double slope;

  /// How far along the road markings are, from 0 to 1.
  double phase = 0;

  void move({required double slope, double? phase}) {
    this.slope = slope;
    this.phase = phase ?? this.phase;
    down.value = _descent(slope);
    notifyListeners();
  }
}

/// Sizes shared by both layers, in the units of a 240 by 500 sketch.
class _Sketch {
  _Sketch(Size size, double roadCenter, double? horizonAt)
    : width = size.width,
      height = size.height,
      center = size.width * roadCenter,
      // Sideways, the road keeps the proportions of an upright screen.
      x = min(size.width, size.height * 0.55) / 240,
      y = size.height / 500,
      horizon =
          size.height * (horizonAt ?? (size.width > size.height ? 0.6 : 0.64));

  final double width;
  final double height;
  final double center;
  final double x;
  final double y;
  final double horizon;
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.motion, this.roadCenter, this.horizonAt)
    : super(repaint: motion.down);

  final _Motion motion;
  final double roadCenter;
  final double? horizonAt;

  /// Mountain ridge: share of the width, and height above the horizon.
  static const _ridge = [
    (0.0, 38.0),
    (0.18, 64.0),
    (0.35, 24.0),
    (0.5, 12.0),
    (0.68, 50.0),
    (0.82, 32.0),
    (1.0, 70.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sketch = _Sketch(size, roadCenter, horizonAt);
    final s = (
      width: sketch.width,
      height: sketch.height,
      center: sketch.center,
      x: sketch.x,
      y: sketch.y,
      horizon: sketch.horizon - motion.down.value * 0.164 * sketch.height,
    );
    final sky = Rect.fromLTWH(0, 0, s.width, s.horizon + 8 * s.y);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff080b26), Color(0xff3b2a63), Color(0xffe7825f)],
          stops: [0, 0.7, 1],
        ).createShader(sky),
    );
    canvas.drawCircle(
      Offset(s.center, s.horizon),
      36 * s.x,
      Paint()..color = const Color(0xffffc37a),
    );
    final ridge = Path()..moveTo(0, s.horizon + 8 * s.y);
    for (final (across, up) in _ridge) {
      // The dip in the ridge stays behind the road, so the sun shows.
      final x = across <= 0.5
          ? across * 2 * s.center
          : s.center + (across - 0.5) * 2 * (s.width - s.center);
      ridge.lineTo(x, s.horizon - up * s.y);
    }
    ridge
      ..lineTo(s.width, s.horizon + 8 * s.y)
      ..close();
    canvas.drawPath(ridge, Paint()..color = const Color(0xff2a2150));
    canvas.drawRect(
      Rect.fromLTRB(0, s.horizon, s.width, s.height),
      Paint()..color = const Color(0xff101a24),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.motion != motion ||
      old.roadCenter != roadCenter ||
      old.horizonAt != horizonAt;
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.motion, this.roadCenter, this.horizonAt)
    : super(repaint: motion);

  final _Motion motion;
  final double roadCenter;
  final double? horizonAt;

  static const _dashes = 9;
  static const _postPairs = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final s = _Sketch(size, roadCenter, horizonAt);
    final slope = motion.slope;
    final phase = motion.phase;
    final up = (slope / 20).clamp(0.0, 1.0);
    final down = _descent(slope);
    final horizon = s.horizon - down * 0.164 * s.height;
    // Where the road goes out of sight: up on a hilltop, or down at an edge.
    final top = s.horizon + (down * 0.085 - up * 0.17) * s.height;

    double sway(double u) =>
        sin((1 - u) * 2.2) * (1 - u) * (up + down) * 27 * s.x;
    double middle(double u) => s.center + sway(u);

    // Half the road's width, from the far end (0) to the rider (1). It always
    // narrows into the distance, however steep.
    double half(double u) {
      final far = (3 + down * 20) * s.x;
      return far + (150 * s.x - far) * pow(u, 1.35 + up * 0.5);
    }

    double edge(double u, int side) => middle(u) + side * half(u);
    double drop(double u) =>
        top + (s.height - top) * pow(u, 1.25 - up * 0.25 + down * 0.2);

    if (down > 0) _paintValley(canvas, s, horizon, top, middle(0), down);
    _paintGround(canvas, s, top, middle(0), up, down);

    final color = slopeColor(slope);
    final road = Path();
    final left = Path();
    final right = Path();
    const steps = 32;
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      final y = drop(u);
      if (i == 0) {
        road.moveTo(edge(u, -1), y);
        left.moveTo(edge(u, -1), y);
        right.moveTo(edge(u, 1), y);
      } else {
        road.lineTo(edge(u, -1), y);
        left.lineTo(edge(u, -1), y);
        right.lineTo(edge(u, 1), y);
      }
    }
    for (var i = steps; i >= 0; i--) {
      road.lineTo(edge(i / steps, 1), drop(i / steps));
    }
    canvas.drawPath(road..close(), Paint()..color = const Color(0xff262d3d));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5 * s.x
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas
      ..drawPath(left, line)
      ..drawPath(right, line);

    final paint = Paint();
    for (var i = 0; i < _dashes; i++) {
      final u = (i + phase) / _dashes;
      final end = min(1.0, u + 0.045);
      final near = (0.4 + u * u * 5) * s.x;
      canvas.drawPath(
        Path()
          ..moveTo(middle(u) - near / 3, drop(u))
          ..lineTo(middle(u) + near / 3, drop(u))
          ..lineTo(middle(end) + near, drop(end))
          ..lineTo(middle(end) - near, drop(end))
          ..close(),
        paint..color = Colors.white.withValues(alpha: 0.25 + u * 0.6),
      );
    }

    for (var i = 0; i < _postPairs; i++) {
      final u = min(1.0, (i + phase) / _postPairs);
      for (final side in const [-1, 1]) {
        final x = edge(u, side) + side * (3 + u * u * 22) * s.x;
        final y = drop(u);
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y - (3 + u * u * 34) * s.y),
          paint
            ..strokeWidth = (0.8 + u * u * 4) * s.x
            ..color = color.withValues(alpha: 0.3 + u * 0.7),
        );
      }
    }
  }

  /// The land under the road: nearly flat, rounding into a hill as the road
  /// climbs and into the edge of a drop as it falls.
  void _paintGround(
    Canvas canvas,
    _Sketch s,
    double top,
    double crest,
    double up,
    double down,
  ) {
    double mix(double a, double b, double t) => a + (b - a) * t;
    double ease(double t) => t * t * (3 - 2 * t);
    final hill = ease((up * 20 / 3).clamp(0.0, 1.0));
    final brink = ease((down * 12 / 3).clamp(0.0, 1.0));
    final side = mix(
      top + mix(10 * s.y, 0.028 * s.height, brink),
      s.horizon + 0.065 * s.height,
      hill,
    );
    final peak = top - mix(mix(6 * s.y, 0, brink), 7 * s.x, hill);
    // On a flat screen as on a tall one, the hill is as wide as there is room.
    final wide = max(s.width * 0.7, 240 * s.x) * (0.95 - up * 0.12);
    final from = -40 * s.x, to = s.width + 40 * s.x;
    double control(double flat, double round) => mix(flat, round, hill);
    final ground = Path()
      ..moveTo(from, side)
      ..cubicTo(
        control(mix(from, crest, 1 / 3), crest - wide * 0.55),
        control(mix(side, peak, 2 / 3), s.horizon + 0.022 * s.height),
        control(mix(from, crest, 2 / 3), crest - wide * 0.34),
        peak,
        crest,
        peak,
      )
      ..cubicTo(
        control(mix(crest, to, 1 / 3), crest + wide * 0.34),
        peak,
        control(mix(crest, to, 2 / 3), crest + wide * 0.55),
        control(mix(peak, side, 1 / 3), s.horizon + 0.022 * s.height),
        to,
        side,
      )
      ..lineTo(to, s.height)
      ..lineTo(from, s.height)
      ..close();
    final box = Rect.fromLTRB(0, peak, s.width, s.height);
    canvas.drawPath(
      ground,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xff14222e), const Color(0xff1d3040), hill)!,
            const Color(0xff121e2a),
          ],
        ).createShader(box),
    );
  }

  /// Seen over the edge of a descent: dark fields, the lights of a village and
  /// the same road again, far below.
  void _paintValley(
    Canvas canvas,
    _Sketch s,
    double horizon,
    double top,
    double edge,
    double down,
  ) {
    final bottom = top + 0.06 * s.height;
    double row(double t) => horizon + (top - horizon) * t;
    canvas.drawRect(
      Rect.fromLTRB(0, horizon, s.width, bottom),
      Paint()..color = const Color(0xff172238),
    );
    canvas.drawPath(
      Path()..addPolygon([
        Offset(0, row(0.45)),
        Offset(s.width * 0.32, row(0.2)),
        Offset(s.width * 0.66, row(0.55)),
        Offset(s.width, row(0.25)),
        Offset(s.width, bottom),
        Offset(0, bottom),
      ], true),
      Paint()..color = const Color(0xff131d30),
    );
    final seen = (down * 6).clamp(0.0, 1.0);
    final deep = top - horizon;
    canvas.drawPath(
      Path()
        ..moveTo(edge, top)
        ..cubicTo(
          s.center + 47 * s.x * deep / (0.2 * s.height),
          row(0.6),
          s.center - 52 * s.x * deep / (0.2 * s.height),
          row(0.3),
          s.center + 6 * s.x,
          horizon + 3 * s.y,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * s.x
        ..color = const Color(0xff89bee2).withValues(alpha: 0.35 * seen),
    );
    final light = Paint()
      ..color = const Color(0xffffd28c).withValues(alpha: min(1, down * 1.4));
    final room = max(4.0, deep - 8 * s.y);
    for (var i = 0; i < 26; i++) {
      canvas.drawCircle(
        Offset(
          _scatter(i) * s.width,
          horizon + 4 * s.y + _scatter(i + 57) * room,
        ),
        1.1 * s.x,
        light,
      );
    }
  }

  /// A number from 0 to 1 that is the same every time for the same [n].
  static double _scatter(int n) {
    final v = sin(n * 127.1) * 43758.5453;
    return v - v.floorToDouble();
  }

  @override
  bool shouldRepaint(_RoadPainter old) =>
      old.motion != motion ||
      old.roadCenter != roadCenter ||
      old.horizonAt != horizonAt;
}
