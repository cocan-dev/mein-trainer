import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'effort.dart';

/// The road ahead at dusk. It rises into a hill on a climb, falls away over a
/// crest on a descent, and passes by at the speed of the wheel.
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
              painter: _SkyPainter(widget.roadCenter, widget.horizonAt),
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

class _Motion extends ChangeNotifier {
  _Motion(this.slope);

  /// The slope as drawn, on its way to the one set.
  double slope;

  /// How far along the road markings are, from 0 to 1.
  double phase = 0;

  void move({required double slope, double? phase}) {
    this.slope = slope;
    this.phase = phase ?? this.phase;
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
  _SkyPainter(this.roadCenter, this.horizonAt);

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
    final s = _Sketch(size, roadCenter, horizonAt);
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
      old.roadCenter != roadCenter || old.horizonAt != horizonAt;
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
    final up = max(slope, 0);
    final down = max(-slope, 0);
    // Climbing lifts the far end of the road; descending sinks it.
    final top = s.horizon - (up * 4.2 - down * 3.4) * s.y;
    final half = (4 + up * 1.5 + down * 6) * s.x;
    final bend = up * 1.6 - down * 1.2;

    // The road's edge, from the far end (0) to the rider (1).
    double edge(double u, int side) {
      final q = 1 - u;
      return s.center +
          side *
              (half * q * q +
                  2 * (half + (55 - bend * 1.5) * s.x) * q * u +
                  150 * s.x * u * u);
    }

    double drop(double u) =>
        top +
        (s.height - top) * u * (u * 0.45 + 0.55) +
        bend * s.y * 2 * u * (1 - u);

    final color = slopeColor(slope);
    final ground = Path();
    if (slope > 0.3) {
      final foot = s.horizon + 14 * s.y;
      ground
        ..moveTo(-20, foot + 4 * s.y)
        ..cubicTo(
          s.center - 80 * s.x,
          foot,
          s.center - 30 * s.x - half,
          top,
          s.center,
          top - 2,
        )
        ..cubicTo(
          s.center + 30 * s.x + half,
          top,
          s.center + 80 * s.x,
          foot,
          s.width + 20,
          foot + 4 * s.y,
        );
    } else {
      ground
        ..moveTo(-20, top + 10 * s.y)
        ..quadraticBezierTo(
          s.center,
          top - 6 * s.y,
          s.width + 20,
          top + 10 * s.y,
        );
    }
    ground
      ..lineTo(s.width + 20, s.height)
      ..lineTo(-20, s.height)
      ..close();
    canvas.drawPath(ground, Paint()..color = const Color(0xff14222e));

    // Over the crest, the road shows again far below.
    if (slope < -0.3) {
      canvas.drawPath(
        Path()
          ..moveTo(s.center - 3 * s.x, top)
          ..lineTo(s.center - 0.5, s.horizon)
          ..lineTo(s.center + 0.5, s.horizon)
          ..lineTo(s.center + 3 * s.x, top)
          ..close(),
        Paint()..color = const Color(0xff1b2a44),
      );
    }

    final road = Path();
    final left = Path();
    final right = Path();
    const steps = 16;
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
          ..moveTo(s.center - near / 3, drop(u))
          ..lineTo(s.center + near / 3, drop(u))
          ..lineTo(s.center + near, drop(end))
          ..lineTo(s.center - near, drop(end))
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

  @override
  bool shouldRepaint(_RoadPainter old) =>
      old.motion != motion ||
      old.roadCenter != roadCenter ||
      old.horizonAt != horizonAt;
}
