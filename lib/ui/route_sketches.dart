/// The route in a few strokes: its profile, the kilometre ahead and its shape
/// from above. The phone and the TV draw these with the same code.
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import 'effort.dart';

const _green = Color(0xff4fe08f);
const _ghost = Color(0xff8f9bd0);

void _youAreHere(Canvas canvas, Offset at, double direction, double k) {
  final arrow = Path()
    ..moveTo(22, 0)
    ..lineTo(-14, -18)
    ..lineTo(-5, 0)
    ..lineTo(-14, 18)
    ..close();
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(direction)
    ..scale(k)
    ..drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xff11132a),
    )
    ..drawPath(arrow, Paint()..color = Colors.white)
    ..restore();
}

/// The altitude profile in the colors of its steepness, as on the phone, faded
/// as far as the rider has come.
class ProfileSketch extends CustomPainter {
  ProfileSketch(this.track, this.distance, this.best, {this.scale = 1});

  /// 1 is the size it has on the TV.
  final double scale;

  final RouteTrack track;
  final double distance;

  /// Where the best ride of another day is, if there is one.
  final double? best;

  @override
  void paint(Canvas canvas, Size size) {
    // A flat road is not stretched into mountains.
    final range = max(track.highest - track.lowest, 60.0);
    Offset at(double d) => Offset(
      d / track.length * size.width,
      size.height -
          8 * scale -
          (track.elevation(d) - track.lowest) /
              range *
              (size.height - 28 * scale),
    );

    const pieces = 56;
    final piece = track.length / pieces;
    for (var i = 0; i < pieces; i++) {
      final from = i * piece, to = from + piece;
      final grade = (track.elevation(to) - track.elevation(from)) / piece * 100;
      final color = gradeColor(grade);
      final a = at(from), b = at((from + to) / 2), c = at(to);
      canvas.drawPath(
        Path()..addPolygon([
          Offset(a.dx, size.height),
          a,
          b,
          c + const Offset(0.5, 0),
          Offset(c.dx + 0.5, size.height),
        ], true),
        Paint()..color = color.withValues(alpha: to <= distance ? 0.35 : 0.9),
      );
    }
    canvas.drawCircle(
      at(track.length),
      10 * scale,
      Paint()..color = Colors.white,
    );
    if (best case final best?) {
      canvas
        ..drawCircle(at(best), 13 * scale, Paint()..color = Colors.white)
        ..drawCircle(at(best), 10 * scale, Paint()..color = _ghost);
    }
    final me = at(distance);
    _youAreHere(
      canvas,
      me,
      (at(distance + track.length / 50) - me).direction,
      scale,
    );
  }

  @override
  bool shouldRepaint(ProfileSketch old) =>
      old.distance != distance || old.best != best || old.track != track;
}

/// The next kilometre close up: how steep each hundred metres of it is.
class NextKmSketch extends CustomPainter {
  NextKmSketch(this.track, this.distance, {this.scale = 1});

  /// 1 is the size it has on the TV.
  final double scale;

  final RouteTrack track;
  final double distance;

  void _say(Canvas canvas, String words, Offset at, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: words,
        style: TextStyle(
          fontFamily: 'Outfit',
          fontSize: size * scale,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, at - Offset(painter.width / 2, 0))
      ..dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _say(canvas, 'next 1 km', Offset(size.width / 2, -4 * scale), 20);
    final wide = size.width / 10;
    final tall = size.height - 50 * scale;
    for (var n = 0; n < 10; n++) {
      final from = distance + n * 100;
      if (from >= track.length) break;
      final grade = track.elevation(from + 100) - track.elevation(from);
      final h = (grade / 13).clamp(0.05, 1.0) * tall;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          n * wide + 2,
          size.height - h,
          (n + 1) * wide - 2,
          size.height,
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        Paint()..color = gradeColor(grade),
      );
      _say(
        canvas,
        '${grade.round()}',
        Offset(n * wide + wide / 2, size.height - h - 25 * scale),
        21,
      );
    }
  }

  @override
  bool shouldRepaint(NextKmSketch old) =>
      old.distance != distance || old.track != track;
}

/// The route seen from above, as nothing but its shape.
class ShapeSketch extends CustomPainter {
  ShapeSketch(this.track, this.distance, this.others, {this.scale = 1});

  /// 1 is the size it has on the TV.
  final double scale;

  final RouteTrack track;
  final double distance;
  final List<({double distance, Color color})> others;

  @override
  void paint(Canvas canvas, Size size) {
    final minE = track.east.reduce(min), maxE = track.east.reduce(max);
    final minN = track.north.reduce(min), maxN = track.north.reduce(max);
    final room = Rect.fromLTRB(
      24 * scale,
      50 * scale,
      size.width - 40 * scale,
      size.height - 24 * scale,
    );
    final k = min(
      room.width / max(maxE - minE, 1),
      room.height / max(maxN - minN, 1),
    );
    Offset at(double d) {
      final place = (d / track.spacing).clamp(0.0, track.east.length - 1.0);
      final i = min(place.floor(), track.east.length - 2);
      final t = place - i;
      final e = lerpDouble(track.east[i], track.east[i + 1], t)!;
      final n = lerpDouble(track.north[i], track.north[i + 1], t)!;
      return room.center +
          Offset(e - (minE + maxE) / 2, (minN + maxN) / 2 - n) * k;
    }

    Path road(double to) {
      final path = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i <= 240; i++) {
        final p = at(to * i / 240);
        path.lineTo(p.dx, p.dy);
      }
      return path;
    }

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        road(track.length),
        line
          ..strokeWidth = 15 * scale
          ..color = const Color(0x40070918),
      )
      ..drawPath(
        road(track.length),
        line
          ..strokeWidth = 9 * scale
          ..color = const Color(0x80ffffff),
      )
      ..drawPath(road(distance), line..color = _green)
      ..drawCircle(at(0), 10 * scale, Paint()..color = _green);

    final end = at(track.length);
    canvas
      ..drawLine(
        end,
        end - Offset(0, 42 * scale),
        Paint()
          ..strokeWidth = 4 * scale
          ..strokeCap = StrokeCap.round
          ..color = Colors.white,
      )
      ..drawPath(
        Path()
          ..moveTo(end.dx, end.dy - 42 * scale)
          ..lineTo(end.dx + 32 * scale, end.dy - 31 * scale)
          ..lineTo(end.dx, end.dy - 20 * scale)
          ..close(),
        Paint()..color = Colors.white,
      )
      ..drawCircle(end, 8 * scale, Paint()..color = Colors.white);

    for (final other in others) {
      final spot = at(other.distance);
      canvas
        ..drawCircle(spot, 9 * scale, Paint()..color = Colors.white)
        ..drawCircle(spot, 6.5 * scale, Paint()..color = other.color);
    }

    _youAreHere(
      canvas,
      at(distance),
      (at(distance + track.length / 40) - at(max(0, distance - 100))).direction,
      scale,
    );
  }

  @override
  bool shouldRepaint(ShapeSketch old) =>
      old.distance != distance || old.track != track || old.others != others;
}
