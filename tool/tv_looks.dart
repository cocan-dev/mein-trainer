/// Three ways the ride could look on a TV, moving, to choose between in a
/// browser. The road, the rider and the map are the app's own.
///
///     flutter build web -t tool/tv_looks.dart --base-href /tv/ -o build/web/tv
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/routes/famous_routes.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/ui/effort.dart';
import 'package:mein_trainer/ui/ride_art.dart';
import 'package:mein_trainer/ui/rider_art.dart';
import 'package:mein_trainer/ui/route_panels.dart';
import 'package:mein_trainer/ui/route_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final routes = await loadFamousRoutes();
  final track = routes.firstWhere((r) => r.id == 'mont-ventoux').route!.track;
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      home: Looks(track),
    ),
  );
}

const _green = Color(0xff4fe08f);
const _pink = Color(0xffff8f8f);
const _yellow = Color(0xfff5d451);
const _quiet = Color(0xffdcd9f2);
const _glass = Color(0x8011132a);

const _names = ['A · Cockpit', 'B · Race on TV', 'C · The mountain'];
const _about = [
  'Like the display of a sports car. Your power in a big dial on the left, '
      'your body on the right, a round map, and the climb as a thin line below.',
  'Like watching the Tour de France, and you are in it. Who is ahead of whom '
      'on the left, map and numbers on the right, the summit counting down.',
  'The most open one, no boxes at all. The whole climb bottom left and you '
      'move up it, the shape of the road top right, numbers float on the right.',
];

class Looks extends StatefulWidget {
  const Looks(this.track, {super.key});

  final RouteTrack track;

  @override
  State<Looks> createState() => _LooksState();
}

class _LooksState extends State<Looks> with SingleTickerProviderStateMixin {
  RouteTrack get _track => widget.track;
  late final _map = RouteMapImage(_track);
  final _art = RideArt();
  final _motion = RideMotion()
    ..others.addAll([
      OtherRider('w-sprinter', const Color(0xffd8362f), 0.9, 'Lea'),
      OtherRider('m-rouleur', const Color(0xff7a4fd0), -0.7, 'Tom'),
    ]);
  final _figures = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  var _distance = 9000.0;
  var _seconds = 0.0;
  var _sinceFigures = 0.0;
  var _look = ((int.tryParse(Uri.base.queryParameters['look'] ?? '') ?? 1) - 1)
      .clamp(0, 2);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration elapsed) {
    final dt = min((elapsed - _last).inMicroseconds / 1e6, 0.1);
    _last = elapsed;
    _seconds += dt;
    _distance += 17 / 3.6 * dt;
    if (_distance > _track.length - 400) _distance = 500;
    _motion.others[0].distance = _distance + 25;
    _motion.others[1].distance = _distance + 70;
    _motion.move(
      distance: _distance,
      pedals: _seconds * 1.43,
      clock: _seconds,
      speed: 17,
    );
    _sinceFigures += dt;
    if (_sinceFigures >= 0.25) {
      _sinceFigures = 0;
      _figures.value++;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    _figures.dispose();
    _art.dispose();
    _map.dispose();
    super.dispose();
  }

  int get _watts => (231 + sin(_seconds / 2) * 28).round();
  int get _heart => (152 + sin(_seconds / 3) * 5).round();
  int get _cadence => (86 + sin(_seconds / 2.4) * 4).round();
  String get _time {
    final t = 2538 + _seconds.floor();
    return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
  }

  String get _slope => '${_track.grade(_distance).toStringAsFixed(1)}%';
  String get _left =>
      '${((_track.length - _distance) / 1000).toStringAsFixed(1)} km';

  Widget _text(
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

  Widget _number(
    String value,
    String label,
    double size, {
    Color color = Colors.white,
    CrossAxisAlignment align = CrossAxisAlignment.center,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: align,
    children: [
      _text(value, size, color: color),
      _text(
        label,
        max(17, size * 0.28),
        color: _quiet,
        weight: FontWeight.w500,
      ),
    ],
  );

  Widget _panel(Widget child, {double radius = 28}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
    decoration: BoxDecoration(
      color: _glass,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0x26ffffff)),
    ),
    child: child,
  );

  Widget _mapView() => ClipRect(
    child: CustomPaint(
      size: Size.infinite,
      painter: RouteMapPainter(map: _map, motion: _motion, follow: true),
    ),
  );

  Widget _live(Widget Function() build) => ValueListenableBuilder(
    valueListenable: _figures,
    builder: (_, _, _) => build(),
  );

  List<Widget> _cockpit() => [
    Positioned(
      left: 44,
      bottom: 100,
      width: 310,
      height: 310,
      child: _live(
        () => CustomPaint(
          painter: _Dial(_watts / 340),
          child: Center(child: _number('$_watts', 'watts', 118, color: _green)),
        ),
      ),
    ),
    Positioned(
      left: 56,
      top: 40,
      child: _live(
        () => _number(_time, 'ride time', 64, align: CrossAxisAlignment.start),
      ),
    ),
    Positioned(
      right: 48,
      top: 36,
      width: 270,
      height: 270,
      child: Container(
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x66ffffff), width: 3),
        ),
        child: ClipOval(child: Opacity(opacity: 0.72, child: _mapView())),
      ),
    ),
    Positioned(
      right: 48,
      bottom: 100,
      width: 230,
      child: _live(
        () => _panel(
          Column(
            spacing: 18,
            children: [
              _number('$_heart', 'heart bpm', 82, color: _pink),
              _number('$_cadence', 'cadence', 70),
              _number(_slope, 'slope', 62, color: _yellow),
            ],
          ),
          radius: 115,
        ),
      ),
    ),
    Positioned(
      left: 48,
      right: 48,
      bottom: 18,
      height: 72,
      child: _live(
        () => CustomPaint(painter: _Ribbon(_track, _distance, _left)),
      ),
    ),
  ];

  List<Widget> _race() {
    Widget rider(String place, String name, String gap, Color color) =>
        Container(
          width: 310,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: name == 'You' ? const Color(0xb31f9d75) : _glass,
            borderRadius: BorderRadius.circular(14),
            border: Border(left: BorderSide(color: color, width: 7)),
          ),
          child: Row(
            children: [
              SizedBox(width: 34, child: _text(place, 30, color: _quiet)),
              Expanded(child: _text(name, 30)),
              _text(gap, 25, weight: FontWeight.w600),
            ],
          ),
        );
    return [
      Positioned(
        left: 44,
        top: 38,
        child: _live(
          () => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                color: _yellow,
                child: const Text(
                  'MONT VENTOUX',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    color: Color(0xff11132a),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 10, 26, 14),
                color: _glass,
                child: _number(
                  _left,
                  'to the summit',
                  78,
                  align: CrossAxisAlignment.start,
                ),
              ),
              const SizedBox(height: 28),
              rider('1', 'Tom', '70 m ahead', const Color(0xff7a4fd0)),
              rider('2', 'Lea', '25 m ahead', const Color(0xffd8362f)),
              rider('3', 'You', '', _green),
            ],
          ),
        ),
      ),
      Positioned(
        right: 44,
        top: 38,
        width: 300,
        height: 280,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Opacity(opacity: 0.7, child: _mapView()),
        ),
      ),
      Positioned(
        right: 44,
        top: 334,
        width: 300,
        child: _live(
          () => _panel(
            Column(
              spacing: 14,
              children: [
                _number('$_watts', 'watts', 128, color: _green),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _number('$_heart', 'heart bpm', 62, color: _pink),
                    _number('$_cadence', 'cadence', 62),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: 44,
        bottom: 38,
        child: _live(
          () => _panel(
            Row(
              spacing: 36,
              children: [
                _number(_slope, 'slope', 58, color: _yellow),
                _number(_time, 'ride time', 58),
              ],
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _mountain() => [
    // Only a shading toward the sides, so white numbers read on any sky.
    const Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xb3070918),
              Color(0x00070918),
              Color(0x00070918),
              Color(0xb3070918),
            ],
            stops: [0, 0.27, 0.73, 1],
          ),
        ),
      ),
    ),
    Positioned(
      left: 40,
      top: 28,
      child: _live(
        () => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            _number(_left, 'to go', 104, align: CrossAxisAlignment.start),
            _text(
              '${(_distance / 1000).toStringAsFixed(1)} of '
              '${(_track.length / 1000).toStringAsFixed(1)} km done · '
              '${(_distance / _track.length * 100).round()}%',
              27,
              color: _green,
              weight: FontWeight.w600,
            ),
          ],
        ),
      ),
    ),
    Positioned(
      left: 36,
      bottom: 28,
      width: 420,
      height: 290,
      child: _live(() => CustomPaint(painter: _Mountain(_track, _distance))),
    ),
    Positioned(
      right: 52,
      top: 34,
      width: 300,
      height: 250,
      child: _live(() => CustomPaint(painter: _RouteShape(_track, _distance))),
    ),
    Positioned(
      right: 52,
      bottom: 30,
      child: _live(
        () => Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 8,
          children: [
            _number(
              '$_watts',
              'watts',
              140,
              color: _green,
              align: CrossAxisAlignment.end,
            ),
            _number(
              '$_heart',
              'heart bpm',
              76,
              color: _pink,
              align: CrossAxisAlignment.end,
            ),
            Row(
              spacing: 34,
              children: [
                _number('$_cadence', 'cadence', 64),
                _number(_slope, 'slope', 64, color: _yellow),
                _number(_time, 'ride time', 64),
              ],
            ),
          ],
        ),
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff0b0c1a),
    body: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final (i, name) in _names.indexed)
                ChoiceChip(
                  label: Text(name, style: const TextStyle(fontSize: 17)),
                  selected: i == _look,
                  onSelected: (_) => setState(() => _look = i),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              _about[_look],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: _quiet),
            ),
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                child: Container(
                  width: 1280,
                  height: 720,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(color: Colors.black),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: RouteViewPainter(
                              track: _track,
                              motion: _motion,
                              art: _art,
                              rider: 'w-climber',
                              jersey: Color(riderLook('w-climber').jersey),
                            ),
                          ),
                        ),
                      ),
                      ...switch (_look) {
                        0 => _cockpit(),
                        1 => _race(),
                        _ => _mountain(),
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// An open ring that fills with the power, in the color of the effort.
class _Dial extends CustomPainter {
  _Dial(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(14);
    canvas.drawCircle(rect.center, rect.width / 2, Paint()..color = _glass);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x33ffffff);
    const start = pi * 0.75, sweep = pi * 1.5;
    canvas.drawArc(rect, start, sweep, false, ring);
    canvas.drawArc(
      rect,
      start,
      sweep * share.clamp(0, 1),
      false,
      ring..color = powerZone((share * 340).round(), 250).color,
    );
  }

  @override
  bool shouldRepaint(_Dial old) => old.share != share;
}

void _label(
  Canvas canvas,
  String words,
  Offset at,
  double size, {
  double align = 0,
  Color color = Colors.white,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: words,
      style: TextStyle(
        fontFamily: 'Outfit',
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        shadows: const [Shadow(color: Color(0xcc000000), blurRadius: 8)],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, at - Offset(painter.width * align, 0));
  painter.dispose();
}

/// The climb as one thin line across the screen, colored by how steep it is,
/// with an arrow where you are.
class _Ribbon extends CustomPainter {
  _Ribbon(this.track, this.distance, this.left);

  final RouteTrack track;
  final double distance;
  final String left;

  @override
  void paint(Canvas canvas, Size size) {
    const parts = 160;
    final top = size.height - 16;
    for (var i = 0; i < parts; i++) {
      final from = i / parts, to = (i + 1) / parts;
      final color = gradeColor(track.grade((from + to) / 2 * track.length));
      canvas.drawRect(
        Rect.fromLTRB(from * size.width, top, to * size.width + 0.6, top + 12),
        Paint()
          ..color = color.withValues(
            alpha: from * track.length < distance ? 1 : 0.4,
          ),
      );
    }
    final x = distance / track.length * size.width;
    canvas.drawPath(
      Path()
        ..moveTo(x + 18, top + 6)
        ..lineTo(x - 12, top - 14)
        ..lineTo(x - 12, top + 26)
        ..close(),
      Paint()..color = Colors.white,
    );
    _label(canvas, 'you', Offset(x, top - 46), 22, align: 0.5);
    _label(
      canvas,
      'summit in $left',
      Offset(size.width, top - 46),
      22,
      align: 1,
    );
  }

  @override
  bool shouldRepaint(_Ribbon old) => old.distance != distance;
}

/// The altitude profile from foot to summit, green as far as you have come,
/// with an arrow where you are.
class _Mountain extends CustomPainter {
  _Mountain(this.track, this.distance);

  final RouteTrack track;
  final double distance;

  @override
  void paint(Canvas canvas, Size size) {
    final top = 122.0, bottom = size.height - 34;
    Offset at(double d) => Offset(
      d / track.length * size.width,
      bottom -
          (track.elevation(d) - track.lowest) /
              (track.highest - track.lowest) *
              (bottom - top),
    );
    Path ground(double to) {
      final path = Path()..moveTo(0, bottom);
      for (var i = 0; i <= 120; i++) {
        final p = at(to * i / 120);
        path.lineTo(p.dx, p.dy);
      }
      return path
        ..lineTo(at(to).dx, bottom)
        ..close();
    }

    canvas
      ..drawPath(ground(track.length), Paint()..color = const Color(0x45ffffff))
      ..drawPath(
        ground(distance),
        Paint()..color = _green.withValues(alpha: 0.72),
      );

    final here = track.elevation(distance);
    _label(canvas, 'you are at', Offset.zero, 21, color: _quiet);
    _label(canvas, '${here.round()} m', const Offset(0, 24), 52);
    _label(
      canvas,
      '${(track.highest - here).round()} m still to climb',
      const Offset(0, 84),
      22,
      color: _quiet,
    );
    _label(
      canvas,
      'summit ${track.highest.round()} m',
      Offset(size.width, top - 34),
      21,
      align: 1,
    );
    _label(canvas, 'start', Offset(0, bottom + 6), 20, color: _quiet);
    _label(canvas, 'summit', Offset(size.width, bottom + 6), 20, align: 1);

    final me = at(distance);
    final ahead = at(distance + 400) - me;
    canvas
      ..save()
      ..translate(me.dx, me.dy)
      ..rotate(ahead.direction);
    final arrow = Path()
      ..moveTo(22, 0)
      ..lineTo(-14, -18)
      ..lineTo(-5, 0)
      ..lineTo(-14, 18)
      ..close();
    canvas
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

  @override
  bool shouldRepaint(_Mountain old) => old.distance != distance;
}

/// The route seen from above, as nothing but its shape: green as far as you
/// have come, with an arrow where you are.
class _RouteShape extends CustomPainter {
  _RouteShape(this.track, this.distance);

  final RouteTrack track;
  final double distance;

  @override
  void paint(Canvas canvas, Size size) {
    final minE = track.east.reduce(min), maxE = track.east.reduce(max);
    final minN = track.north.reduce(min), maxN = track.north.reduce(max);
    // Room for the words at the ends and the width of the line.
    final room = Rect.fromLTRB(40, 38, size.width - 40, size.height - 38);
    final k = min(room.width / (maxE - minE), room.height / (maxN - minN));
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
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(road(track.length), line..color = const Color(0x55ffffff))
      ..drawPath(road(distance), line..color = _green);

    final start = at(0), summit = at(track.length);
    canvas
      ..drawCircle(start, 10, Paint()..color = _green)
      ..drawCircle(summit, 10, Paint()..color = Colors.white);
    _label(
      canvas,
      'start',
      start + const Offset(0, 14),
      20,
      align: 0.5,
      color: _quiet,
    );
    _label(canvas, 'summit', summit + const Offset(0, -40), 20, align: 0.5);

    final me = at(distance);
    canvas
      ..save()
      ..translate(me.dx, me.dy)
      ..rotate((at(distance + 500) - at(max(0, distance - 100))).direction);
    final arrow = Path()
      ..moveTo(22, 0)
      ..lineTo(-14, -18)
      ..lineTo(-5, 0)
      ..lineTo(-14, 18)
      ..close();
    canvas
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

  @override
  bool shouldRepaint(_RouteShape old) => old.distance != distance;
}
