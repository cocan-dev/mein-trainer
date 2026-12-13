/// The route from above, and from the side: the small map and the altitude
/// profile that go with the road view.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import 'effort.dart';
import 'route_view.dart';

const _mine = Color(0xff1d9e75);
const _ghost = Color(0xff8f9bd0);
const _quiet = Color(0xffb9b6da);

/// The route and the land around it, drawn once and then only moved.
class RouteMapImage {
  RouteMapImage(this.track) {
    final minE = track.east.reduce(min), maxE = track.east.reduce(max);
    final minN = track.north.reduce(min), maxN = track.north.reduce(max);
    final wide = maxE - minE + 2 * _margin, tall = maxN - minN + 2 * _margin;
    // Long routes are drawn smaller, to keep the picture small.
    pixelsPerMetre = min(0.3, 2048 / max(wide, tall));
    _west = minE - _margin;
    _north = maxN + _margin;
    image = _draw(wide * pixelsPerMetre, tall * pixelsPerMetre);
  }

  static const _margin = 700.0;

  final RouteTrack track;
  late final double pixelsPerMetre;
  late final double _west;
  late final double _north;
  late final ui.Image image;

  Offset spot(double distance) {
    final place = (distance / track.spacing).clamp(
      0.0,
      track.east.length - 1.0,
    );
    final i = min(place.floor(), track.east.length - 2);
    final t = place - i;
    return Offset(
      (ui.lerpDouble(track.east[i], track.east[i + 1], t)! - _west) *
          pixelsPerMetre,
      (_north - ui.lerpDouble(track.north[i], track.north[i + 1], t)!) *
          pixelsPerMetre,
    );
  }

  ui.Image _draw(double width, double height) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xffdfe6d2),
    );
    final chance = Random(7);
    for (var i = 0; i < 90; i++) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(
            chance.nextDouble() * width,
            height * (0.2 + 0.8 * chance.nextDouble()),
          ),
          width: 30 + chance.nextDouble() * 80,
          height: 20 + chance.nextDouble() * 55,
        ),
        Paint()..color = const Color(0xffc3d6ae),
      );
    }
    // Height lines around the summit.
    final top = spot(track.length);
    final contour = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x47786446);
    for (var ring = 1; track.isClimb && ring < 24; ring++) {
      final path = Path();
      for (var a = 0; a <= 48; a++) {
        final t = a / 48 * 2 * pi;
        final r =
            ring *
            42 *
            (1 + 0.13 * sin(3 * t + ring * 0.35) + 0.08 * sin(7 * t));
        final p = top + Offset(cos(t) * r * 0.85, sin(t) * r);
        a == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      c.drawPath(path, contour);
    }

    final picture = recorder.endRecording();
    final image = picture.toImageSync(width.ceil(), height.ceil());
    picture.dispose();
    return image;
  }

  /// The road between two distances, a point every [step] metres.
  Path stretch(double from, double to, [double step = 15]) {
    final start = spot(from);
    final path = Path()..moveTo(start.dx, start.dy);
    for (var s = from + step; s < to; s += step) {
      final p = spot(s);
      path.lineTo(p.dx, p.dy);
    }
    final end = spot(to);
    return path..lineTo(end.dx, end.dy);
  }

  /// The whole road, coarse enough to draw all at once.
  late final Path whole = stretch(0, track.length, max(15, track.length / 600));

  void dispose() => image.dispose();
}

/// The map following the rider with the road ahead upwards, or else the whole
/// route.
class RouteMapPainter extends CustomPainter {
  RouteMapPainter({
    required this.map,
    required this.motion,
    required this.follow,
  }) : super(repaint: motion);

  final RouteMapImage map;
  final RideMotion motion;
  final bool follow;

  @override
  void paint(Canvas canvas, Size size) {
    final track = map.track;
    final d = motion.distance;
    final here = map.spot(d);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xffdfe6d2),
    );
    final double k;
    canvas.save();
    if (follow) {
      // About 700 metres across.
      k = size.width / (700 * map.pixelsPerMetre);
      canvas
        ..translate(size.width / 2, size.height * 0.68)
        ..rotate(-track.heading(d + 60))
        ..scale(k)
        ..translate(-here.dx, -here.dy);
    } else {
      k = min(size.width / map.image.width, size.height / map.image.height);
      canvas
        ..translate(size.width / 2, size.height / 2)
        ..scale(k)
        ..translate(-map.image.width / 2, -map.image.height / 2);
    }
    canvas.drawImage(
      map.image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.low,
    );

    // Widths are in pixels of the screen, whatever the scale.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final wide = follow ? 6.0 : 3.0;
    if (follow) {
      // Only the road near enough to be seen.
      final from = max(0.0, d - 800), to = min(track.length, d + 1200);
      canvas.drawPath(
        map.stretch(from, to),
        line
          ..strokeWidth = (wide + 3) / k
          ..color = Colors.white,
      );
      line.strokeWidth = wide / k;
      for (var s = from; s < to; s += 100) {
        final end = min(s + 100, to);
        canvas.drawPath(
          map.stretch(s, end),
          line..color = gradeColor(track.grade((s + end) / 2)),
        );
      }
    } else {
      canvas
        ..drawPath(
          map.whole,
          line
            ..strokeWidth = (wide + 3) / k
            ..color = Colors.white,
        )
        ..drawPath(
          map.whole,
          line
            ..strokeWidth = wide / k
            ..color = const Color(0xffe8843c),
        );
    }

    void dot(Offset at, double r, Color color) => canvas
      ..drawCircle(at, (r + 2) / k, Paint()..color = Colors.white)
      ..drawCircle(at, r / k, Paint()..color = color);
    for (final other in motion.others) {
      dot(map.spot(other.distance), 3, other.faded ? _ghost : other.jersey);
    }
    // You are an arrow, pointing the way you ride.
    final arrow = Path()
      ..moveTo(0, -12)
      ..lineTo(9, 9)
      ..lineTo(0, 4)
      ..lineTo(-9, 9)
      ..close();
    canvas
      ..save()
      ..translate(here.dx, here.dy)
      ..rotate(track.heading(d))
      ..scale(1 / k)
      ..drawPath(
        arrow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      )
      ..drawPath(arrow, Paint()..color = _mine)
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(RouteMapPainter old) =>
      old.map != map || old.motion != motion || old.follow != follow;
}

/// The whole climb seen from the side, or the next kilometre close up.
class RouteProfilePainter extends CustomPainter {
  RouteProfilePainter({
    required this.track,
    required this.motion,
    required this.near,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final RouteTrack track;
  final RideMotion motion;
  final bool near;

  void _text(
    Canvas canvas,
    String text,
    Offset at, {
    Color color = _quiet,
    double align = 0,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'Outfit', fontSize: 11, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // [align] 0 starts at the point, 0.5 centers on it, 1 ends there.
    painter.paint(canvas, at - Offset(painter.width * align, 0));
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) =>
      near ? _paintNear(canvas, size) : _paintAll(canvas, size);

  void _paintNear(Canvas canvas, Size size) {
    final d = motion.distance;
    _text(canvas, 'next 1 km, slope of each 100 m', const Offset(10, 4));
    final wide = (size.width - 20) / 10;
    final tall = size.height - 52;
    for (var n = 0; n < 10; n++) {
      final from = d + n * 100;
      if (from >= track.length) break;
      final grade = track.elevation(from + 100) - track.elevation(from);
      final h = (grade / 13).clamp(0.04, 1.0) * tall;
      final left = 10 + n * wide;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left + 1,
          size.height - 16 - h,
          left + wide - 1,
          size.height - 16,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()..color = gradeColor(grade),
      );
      _text(
        canvas,
        '${grade.round()}%',
        Offset(left + wide / 2, size.height - 31 - h),
        color: Colors.white,
        align: 0.5,
      );
      _text(
        canvas,
        '${(n + 1) * 100}',
        Offset(left + wide / 2, size.height - 15),
        align: 0.5,
      );
    }
  }

  void _paintAll(Canvas canvas, Size size) {
    final d = motion.distance;
    // [above] keeps the rider's height clear of the title when they are high up.
    const left = 44.0, right = 10.0, above = 42.0, below = 16.0;
    final low = track.lowest;
    // Small differences in height must not look like mountains.
    final rise = max(200.0, track.highest - low);
    double x(double s) => left + s / track.length * (size.width - left - right);
    double y(double e) =>
        size.height - below - (e - low) / rise * (size.height - above - below);

    final climb = track.isClimb;
    _text(
      canvas,
      climb ? 'The climb' : 'The route',
      const Offset(8, 4),
      color: Colors.white,
    );
    var at = size.width - 8;
    for (final (grade, name) in const [
      (11.0, '11%+'),
      (9.0, '9–11'),
      (6.0, '6–9'),
      (0.0, 'under 6'),
    ]) {
      _text(canvas, name, Offset(at, 4), align: 1);
      at -= name.length * 5.6 + 6;
      canvas.drawRect(
        Rect.fromLTWH(at - 8, 7, 8, 8),
        Paint()..color = gradeColor(grade),
      );
      at -= 16;
    }

    const steps = [50.0, 100.0, 250.0, 500.0, 1000.0];
    final step = steps.firstWhere((s) => rise / s <= 3, orElse: () => 1000);
    final grid = Paint()..color = const Color(0x1fffffff);
    for (var e = (low / step).ceil() * step; e <= low + rise; e += step) {
      canvas.drawLine(
        Offset(left, y(e)),
        Offset(size.width - right, y(e)),
        grid,
      );
      _text(canvas, '${e.round()} m', Offset(left - 4, y(e) - 7), align: 1);
    }

    final piece = track.length / 56;
    for (var i = 0; i < 56; i++) {
      final from = i * piece, to = from + piece;
      final grade = (track.elevation(to) - track.elevation(from)) / piece * 100;
      final color = gradeColor(grade);
      canvas.drawPath(
        Path()..addPolygon([
          Offset(x(from), size.height - below),
          Offset(x(from), y(track.elevation(from))),
          Offset(x((from + to) / 2), y(track.elevation((from + to) / 2))),
          Offset(x(to) + 0.5, y(track.elevation(to))),
          Offset(x(to) + 0.5, size.height - below),
        ], true),
        Paint()..color = to <= d ? color.withValues(alpha: 0.35) : color,
      );
    }

    final km = track.length / 1000;
    final every = const [
      1,
      2,
      5,
      10,
      20,
      50,
    ].firstWhere((s) => km / s <= 7, orElse: () => 100);
    for (var k = every; k < km - every / 3; k += every) {
      _text(
        canvas,
        '$k km',
        Offset(x(k * 1000), size.height - below + 1),
        align: 0.5,
      );
    }

    for (final other in motion.others) {
      if (!other.faded) continue;
      final s = other.distance.clamp(0.0, track.length);
      canvas.drawCircle(
        Offset(x(s), y(track.elevation(s))),
        4,
        Paint()..color = _ghost,
      );
    }
    final here = Offset(x(d), y(track.elevation(d)));
    canvas
      ..drawLine(
        Offset(here.dx, size.height - below),
        here,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2,
      )
      ..drawCircle(here, 7, Paint()..color = Colors.white)
      ..drawCircle(here, 5, Paint()..color = _mine);

    _text(
      canvas,
      'you: ${track.elevation(d).round()} m',
      // Above the dot, but never off either side.
      Offset(here.dx.clamp(left + 30, size.width - 110), here.dy - 23),
      color: Colors.white,
      align: 0.5,
    );
    _text(
      canvas,
      '${climb ? 'summit' : 'highest'} ${track.highest.round()} m',
      Offset(size.width - right, y(track.highest) - 15),
      color: Colors.white,
      align: 1,
    );
    // On the title's line, where the rider's height cannot run into it.
    _text(canvas, 'tap for next 1 km', const Offset(72, 4));
  }

  @override
  bool shouldRepaint(RouteProfilePainter old) =>
      old.track != track || old.motion != motion || old.near != near;
}
