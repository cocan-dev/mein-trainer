/// A ride as the TV shows it: the road over the whole screen, the route on the
/// left and the rider's own numbers on the right.
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import '../ui/effort.dart';
import '../ui/format.dart';
import '../ui/ride_art.dart';
import '../ui/route_view.dart';
import 'tv_message.dart';

const _green = Color(0xff4fe08f);
const _pink = Color(0xffff8f8f);
const _quiet = Color(0xffdcd9f2);

/// Laid out as if for a 720p screen, and scaled to the one there is.
class TvRideView extends StatefulWidget {
  const TvRideView({
    super.key,
    required this.ride,
    required this.track,
    required this.now,
    required this.motion,
    required this.art,
    required this.connected,
  });

  final TvRideStart ride;
  final RouteTrack track;

  /// The figures to show, changed about once a second.
  final TvRideNow now;

  /// Where everyone is, changed with every picture.
  final RideMotion motion;
  final RideArt art;
  final bool connected;

  @override
  State<TvRideView> createState() => _TvRideViewState();
}

class _TvRideViewState extends State<TvRideView> {
  // TVs can cut off the outer 5 %, so nothing to read goes there.
  static const _side = 64.0;
  static const _edge = 40.0;

  /// Words, shadows and shading change once a second, so they are drawn once
  /// and kept as a picture over the moving road. Drawing them anew every time
  /// is more than a TV can do.
  final _kept = SnapshotController(allowSnapshotting: true);

  @override
  void didUpdateWidget(TvRideView old) {
    super.didUpdateWidget(old);
    _kept.clear();
  }

  @override
  void dispose() {
    _kept.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TvRideView(:ride, :track, :now, :motion, :art, :connected) = widget;
    final d = now.distance.clamp(0.0, track.length);
    final watts = now.watts;
    final heart = now.heart;
    final ftp = ride.ftp;
    final maxHeart = ride.maxHeartRate;
    final effort = watts == null || ftp == null ? null : powerZone(watts, ftp);
    final pulse = heart == null || maxHeart == null
        ? null
        : heartZone(heart, maxHeart);
    final grade = track.grade(d);
    final time = formatDuration(Duration(seconds: now.seconds.floor()));
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: 1280,
        height: 720,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RouteViewPainter(
                    track: track,
                    motion: motion,
                    art: art,
                    rider: ride.rider,
                    jersey: Color(ride.jersey),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: SnapshotWidget(
                controller: _kept,
                autoresize: true,
                child: Stack(
                  children: [
                    for (final corner in const [
                      Alignment.topLeft,
                      Alignment.bottomLeft,
                      Alignment.bottomRight,
                    ])
                      Positioned.fill(child: _Shade(corner)),
                    Positioned(
                      left: _side,
                      top: _edge,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Stat(
                            ((track.length - d) / 1000).toStringAsFixed(1),
                            track.isClimb ? 'to the summit' : 'to the finish',
                            112,
                            unit: 'km',
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: 290,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: LinearProgressIndicator(
                                value: d / track.length,
                                minHeight: 10,
                                color: _green,
                                backgroundColor: const Color(0x40ffffff),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _words(
                            '${(d / track.length * 100).round()}% done  ·  $time riding',
                            26,
                            color: _quiet,
                            weight: FontWeight.w600,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: _side,
                      bottom: _edge,
                      width: 370,
                      child: Column(
                        children: [
                          // Long figures get smaller before they meet.
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            spacing: 16,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _Stat(
                                    grade.toStringAsFixed(1),
                                    'slope now',
                                    64,
                                    unit: '%',
                                    color: gradeColor(grade),
                                  ),
                                ),
                              ),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _Stat(
                                    _thousands(track.ascentLeft(d).round()),
                                    'still to climb',
                                    64,
                                    unit: 'm',
                                    right: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: 370,
                            height: 120,
                            child: RepaintBoundary(
                              child: CustomPaint(painter: _Profile(track, d)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: _side,
                      top: _edge,
                      width: 270,
                      height: 200,
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _Shape(track, d)),
                      ),
                    ),
                    Positioned(
                      right: _side,
                      bottom: _edge,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _Stat(
                            watts?.toString() ?? '–',
                            effort == null
                                ? 'watts'
                                : 'watts  ·  ${effort.name}',
                            164,
                            color: effort?.color ?? Colors.white,
                            right: true,
                          ),
                          if (effort != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 7,
                              children: [
                                for (final zone in powerZones)
                                  Container(
                                    width: 52,
                                    height: zone == effort ? 14 : 8,
                                    decoration: BoxDecoration(
                                      color: zone.color.withValues(
                                        alpha: zone == effort ? 1 : 0.35,
                                      ),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 26),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 44,
                            children: [
                              if (heart != null)
                                _Stat(
                                  '$heart',
                                  pulse == null
                                      ? 'heart'
                                      : 'heart  ·  ${pulse.name}',
                                  78,
                                  color: _pink,
                                  right: true,
                                ),
                              _Stat(
                                now.cadence?.toString() ?? '–',
                                'cadence',
                                78,
                                right: true,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!connected || now.paused)
              Align(
                alignment: const Alignment(0, -0.82),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xe611132a),
                    borderRadius: BorderRadius.circular(40),
                  ),
                  child: _words(
                    connected ? 'Paused' : 'Waiting for your phone…',
                    36,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _thousands(int n) =>
    n < 1000 ? '$n' : '${n ~/ 1000},${(n % 1000).toString().padLeft(3, '0')}';

Widget _words(
  String words,
  double size, {
  Color color = Colors.white,
  FontWeight weight = FontWeight.w800,
}) => Text(
  words,
  style: TextStyle(
    fontSize: size,
    height: 1.05,
    color: color,
    fontWeight: weight,
    fontFeatures: const [FontFeature.tabularFigures()],
    shadows: const [Shadow(color: Color(0xaa000000), blurRadius: 12)],
  ),
);

/// A number with its unit beside it and, under both, what it is.
class _Stat extends StatelessWidget {
  const _Stat(
    this.value,
    this.label,
    this.size, {
    this.unit = '',
    this.color = Colors.white,
    this.right = false,
  });

  final String value;
  final String label;
  final double size;
  final String unit;
  final Color color;
  final bool right;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: right
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 8,
        children: [
          _words(value, size, color: color),
          if (unit.isNotEmpty)
            _words(unit, max(28, size * 0.38), weight: FontWeight.w600),
        ],
      ),
      _words(label, 26, color: _quiet, weight: FontWeight.w500),
    ],
  );
}

/// Darkness in a corner, so white words read on sky, grass or snow without a
/// box around them.
class _Shade extends StatelessWidget {
  const _Shade(this.corner);

  final Alignment corner;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: corner,
        radius: 0.95,
        colors: const [Color(0xc4070918), Color(0x80070918), Color(0x00070918)],
        stops: const [0, 0.45, 1],
      ),
    ),
  );
}

void _youAreHere(Canvas canvas, Offset at, double direction) {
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

/// The altitude profile, green as far as the rider has come.
class _Profile extends CustomPainter {
  _Profile(this.track, this.distance);

  final RouteTrack track;
  final double distance;

  @override
  void paint(Canvas canvas, Size size) {
    // A flat road is not stretched into mountains.
    final range = max(track.highest - track.lowest, 60.0);
    Offset at(double d) => Offset(
      d / track.length * size.width,
      size.height -
          8 -
          (track.elevation(d) - track.lowest) / range * (size.height - 28),
    );
    Path ground(double to) {
      final path = Path()..moveTo(0, size.height);
      for (var i = 0; i <= 120; i++) {
        final p = at(to * i / 120);
        path.lineTo(p.dx, p.dy);
      }
      return path
        ..lineTo(at(to).dx, size.height)
        ..close();
    }

    canvas
      ..drawPath(ground(track.length), Paint()..color = const Color(0x45ffffff))
      ..drawPath(
        ground(distance),
        Paint()..color = _green.withValues(alpha: 0.72),
      )
      ..drawCircle(at(track.length), 10, Paint()..color = Colors.white);
    final me = at(distance);
    _youAreHere(canvas, me, (at(distance + track.length / 50) - me).direction);
  }

  @override
  bool shouldRepaint(_Profile old) =>
      old.distance != distance || old.track != track;
}

/// The route seen from above, as nothing but its shape.
class _Shape extends CustomPainter {
  _Shape(this.track, this.distance);

  final RouteTrack track;
  final double distance;

  @override
  void paint(Canvas canvas, Size size) {
    final minE = track.east.reduce(min), maxE = track.east.reduce(max);
    final minN = track.north.reduce(min), maxN = track.north.reduce(max);
    final room = Rect.fromLTRB(24, 50, size.width - 40, size.height - 24);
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
          ..strokeWidth = 15
          ..color = const Color(0x40070918),
      )
      ..drawPath(
        road(track.length),
        line
          ..strokeWidth = 9
          ..color = const Color(0x80ffffff),
      )
      ..drawPath(road(distance), line..color = _green)
      ..drawCircle(at(0), 10, Paint()..color = _green);

    final end = at(track.length);
    canvas
      ..drawLine(
        end,
        end - const Offset(0, 42),
        Paint()
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = Colors.white,
      )
      ..drawPath(
        Path()
          ..moveTo(end.dx, end.dy - 42)
          ..lineTo(end.dx + 32, end.dy - 31)
          ..lineTo(end.dx, end.dy - 20)
          ..close(),
        Paint()..color = Colors.white,
      )
      ..drawCircle(end, 8, Paint()..color = Colors.white);

    _youAreHere(
      canvas,
      at(distance),
      (at(distance + track.length / 40) - at(max(0, distance - 100))).direction,
    );
  }

  @override
  bool shouldRepaint(_Shape old) =>
      old.distance != distance || old.track != track;
}
