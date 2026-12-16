/// A ride as the TV shows it: the road over the whole screen, the route on the
/// left and the rider's own numbers on the right.
library;

import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../routes/race.dart';
import '../routes/race_face.dart';
import '../routes/route_track.dart';
import '../ui/effort.dart';
import '../ui/format.dart';
import '../ui/race_overlays.dart';
import '../ui/ride_art.dart';
import '../ui/road_scene.dart';
import '../ui/route_view.dart';
import '../ui/workout_chart.dart';
import '../weather/weather.dart';
import '../workouts/workout.dart';
import 'tv_message.dart';

const _green = Color(0xff4fe08f);
const _pink = Color(0xffff8f8f);
const _quiet = Color(0xffdcd9f2);
const _blue = Color(0xff2f63e6);
const _ghost = Color(0xff8f9bd0);

/// Laid out as if for a 720p screen, and scaled to the one there is.
class TvRideView extends StatefulWidget {
  const TvRideView({
    super.key,
    required this.ride,
    required this.track,
    required this.now,
    required this.motion,
    required this.art,
    required this.slope,
    required this.speed,
    required this.pace,
    required this.connected,
  });

  final TvRideStart ride;

  /// Null for a free ride and a workout.
  final RouteTrack? track;

  /// The figures to show, changed about once a second.
  final TvRideNow now;

  /// Where everyone is on a route, changed with every picture.
  final RideMotion motion;
  final RideArt art;

  /// What moves the road where there is no route.
  final ValueListenable<double> slope;
  final ValueListenable<double?> speed;
  final ValueListenable<bool> pace;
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
    final now = widget.now;
    final track = widget.track;
    final trouble = !widget.connected
        ? 'Waiting for your phone…'
        : now.trouble ?? (now.paused ? 'Paused' : null);
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: 1280,
        height: 720,
        child: Stack(
          children: [
            Positioned.fill(
              child: track == null
                  ? ValueListenableBuilder(
                      valueListenable: widget.pace,
                      builder: (_, enabled, child) =>
                          TickerMode(enabled: enabled, child: child!),
                      child: RoadScene(
                        slope: widget.slope,
                        speed: widget.speed,
                      ),
                    )
                  : RepaintBoundary(
                      child: CustomPaint(
                        painter: RouteViewPainter(
                          track: track,
                          motion: widget.motion,
                          art: widget.art,
                          rider: widget.ride.rider,
                          jersey: Color(widget.ride.jersey),
                          weather: now.weather,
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
                    if (track != null)
                      ..._route(track)
                    else if (now.workout case final workout?)
                      ..._workout(workout)
                    else
                      ..._free(),
                    Positioned(right: _side, bottom: _edge, child: _you()),
                  ],
                ),
              ),
            ),
            if (trouble != null)
              Align(
                alignment: const Alignment(0, -0.3),
                child: widget.connected && trouble == 'Paused'
                    ? _paused()
                    : _pill(trouble, 36),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String words, double size) => Container(
    constraints: const BoxConstraints(maxWidth: 760),
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
    decoration: BoxDecoration(
      color: const Color(0xe611132a),
      borderRadius: BorderRadius.circular(40),
    ),
    child: _words(words, size),
  );

  String get _time =>
      formatDuration(Duration(seconds: widget.now.seconds.floor()));

  Widget _paused() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 20),
    decoration: BoxDecoration(
      color: const Color(0xe611132a),
      borderRadius: BorderRadius.circular(48),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _words('Paused', 64),
        const SizedBox(height: 6),
        _words(
          '$_time  ·  ${formatKm(widget.now.distance)} km',
          28,
          color: _quiet,
          weight: FontWeight.w600,
        ),
      ],
    ),
  );

  /// A line about the time, with the red dot while the ride is recorded.
  Widget _timeLine(String words, double size) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      if (widget.now.recording)
        Icon(
          Icons.fiber_manual_record,
          size: size * 0.8,
          color: const Color(0xffff5a50),
          semanticLabel: 'Recording',
        ),
      _words(words, size, color: _quiet, weight: FontWeight.w600),
    ],
  );

  List<Widget> _route(RouteTrack track) {
    final now = widget.now;
    final d = now.distance.clamp(0.0, track.length);
    // What the trainer is set to, which is what the phone shows.
    final grade = now.slope;
    final bend = track.bends.where((b) => b > d).firstOrNull;
    final race = now.race;
    return [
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
            _timeLine(
              '${(d / track.length * 100).round()}% done  ·  $_time '
              '${race == null ? 'riding' : 'race'}',
              26,
            ),
            const SizedBox(height: 18),
            if (race != null) ..._standing(race),
            for (final line in race == null ? now.chase : const <String>[])
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _words(
                  line,
                  28,
                  color: line.startsWith('▼')
                      ? _pink
                      : line.startsWith('▲')
                      ? _green
                      : Colors.white,
                  weight: FontWeight.w700,
                ),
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
                      bend != null && bend - d < 300
                          ? 'bend in ${((bend - d) / 10).round() * 10} m'
                          : 'slope now',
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
              child: CustomPaint(
                painter: now.near
                    ? _NextKm(track, d)
                    : _Profile(
                        track,
                        d,
                        now.others
                            .where((o) => o.faded)
                            .map((o) => o.distance)
                            .firstOrNull,
                      ),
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
        child: CustomPaint(painter: _Shape(track, d, now.others)),
      ),
      if (race != null) ..._race(race),
      // A race needs the room for its own words.
      if (now.weather case final weather? when race == null)
        Positioned(
          left: 440,
          right: 350,
          top: _edge,
          child: Center(child: _WeatherLine(weather, track.heading(d))),
        ),
      if (now.news case final news?)
        Align(alignment: const Alignment(0, -0.55), child: _pill(news, 40)),
    ];
  }

  /// Where the rider lies, and the time they still have to sit out.
  List<Widget> _standing(RaceFace race) => [
    Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 12,
      children: [
        _words(race.place, 72),
        _words('of ${race.riders}', 32, color: _quiet, weight: FontWeight.w600),
      ],
    ),
    if (race.owed case final owed?)
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: _blue,
          borderRadius: BorderRadius.circular(18),
        ),
        child: _words(owed, 26, weight: FontWeight.w700),
      ),
  ];

  /// The drafting clock and words, or whatever has the middle of the screen.
  List<Widget> _race(RaceFace race) => [
    if (race.notice case final notice?)
      Align(alignment: const Alignment(0, -0.45), child: _Notice(notice))
    else if (race.words case final words?)
      Positioned(
        left: 410,
        right: 350,
        top: _edge,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xe611132a),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(width: 3, color: toneColor(race.tone)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _words(words, 32, weight: FontWeight.w700),
              ),
            ),
            if (race.seconds case final seconds?)
              _Ring(seconds: seconds, color: toneColor(race.tone)),
          ],
        ),
      ),
  ];

  List<Widget> _free() {
    final now = widget.now;
    return [
      Positioned(
        left: _side,
        top: _edge,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Stat(
              (now.distance / 1000).toStringAsFixed(2),
              'ridden',
              112,
              unit: 'km',
            ),
            const SizedBox(height: 14),
            _timeLine('$_time riding', 34),
          ],
        ),
      ),
      Positioned(
        left: _side,
        bottom: _edge,
        child: _Stat(
          now.slope.toStringAsFixed(1),
          'slope',
          112,
          unit: '%',
          color: slopeColor(now.slope),
        ),
      ),
    ];
  }

  List<Widget> _workout(TvWorkout workout) {
    final now = widget.now;
    final steps = widget.ride.steps;
    return [
      Positioned(
        left: _side,
        top: _edge,
        width: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (workout.left case final left?)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: _Stat(left, 'left in: ${workout.title}', 112),
              )
            else
              _words(workout.title, 56),
            const SizedBox(height: 14),
            if (workout.below case final below?)
              _words(below, 26, color: _quiet, weight: FontWeight.w600),
            if (workout.warning case final warning?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _words(warning, 26, color: _pink),
              ),
          ],
        ),
      ),
      Positioned(
        right: _side,
        top: _edge,
        child: _Stat(
          (now.distance / 1000).toStringAsFixed(2),
          '$_time riding',
          64,
          unit: 'km',
          right: true,
        ),
      ),
      Positioned(
        left: _side,
        bottom: _edge,
        width: 370,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: workout.target != null
                  ? _Stat('${workout.target}', 'target', 84, unit: 'watts')
                  : _Stat(now.slope.toStringAsFixed(1), 'slope', 84, unit: '%'),
            ),
            const SizedBox(height: 18),
            if (steps.isNotEmpty)
              WorkoutChart(
                Workout(widget.ride.name, '', steps),
                height: 120,
                done: workout.done,
              ),
          ],
        ),
      ),
    ];
  }

  /// The rider's own numbers, the same on every kind of ride.
  Widget _you() {
    final now = widget.now;
    final watts = now.watts;
    final heart = now.heart;
    final ftp = now.ftp;
    final maxHeart = now.maxHeartRate;
    final effort = watts == null || ftp == null ? null : powerZone(watts, ftp);
    final pulse = heart == null || maxHeart == null
        ? null
        : heartZone(heart, maxHeart);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Stat(
          watts?.toString() ?? '–',
          effort == null ? 'watts' : 'watts  ·  ${effort.name}',
          164,
          color: effort?.color ?? Colors.white,
          right: true,
        ),
        if (effort != null) ...[
          const SizedBox(height: 8),
          // The zone in words and in place, not by color alone.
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
          spacing: 34,
          children: [
            if (heart != null)
              _Stat(
                '$heart',
                pulse == null ? 'heart' : pulse.name,
                66,
                color: pulse?.color ?? _pink,
                right: true,
              ),
            _Stat(now.cadence?.toString() ?? '–', 'cadence', 66, right: true),
            _Stat(now.speed.round().toString(), 'km/h', 66, right: true),
          ],
        ),
      ],
    );
  }
}

/// The wind as the rider meets it, the temperature and the sky.
class _WeatherLine extends StatelessWidget {
  const _WeatherLine(this.weather, this.heading);

  final Weather weather;
  final double heading;

  @override
  Widget build(BuildContext context) {
    final side = weather.side(heading);
    final color = switch (side) {
      WindSide.head => const Color(0xffffb066),
      WindSide.tail => const Color(0xff6ee7b0),
      WindSide.side || WindSide.calm => _quiet,
    };
    final wind = '${weather.windKmh.round()} km/h';
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          if (side == WindSide.calm)
            const Icon(Icons.air, size: 54, color: _quiet)
          else
            // Up is the way you ride.
            Transform.rotate(
              angle: weather.blows(heading),
              child: Icon(Icons.arrow_upward, size: 60, color: color),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _words('${side.words}  $wind', 30, weight: FontWeight.w700),
              _words(
                [
                  if (side != WindSide.calm) side.effect,
                  '${weather.temperature.round()}°',
                  weather.words,
                ].join('  ·  '),
                23,
                color: color,
                weight: FontWeight.w600,
              ),
              _words('Open-Meteo.com', 14, color: _quiet),
            ],
          ),
        ],
      ),
    );
  }
}

/// A card, a penalty box or being passed, in the middle of the screen. The
/// rider's own numbers stay in sight around it.
class _Notice extends StatelessWidget {
  const _Notice(this.notice);

  final RaceNotice notice;

  @override
  Widget build(BuildContext context) => Container(
    width: 540,
    padding: const EdgeInsets.fromLTRB(32, 26, 32, 30),
    decoration: BoxDecoration(
      color: const Color(0xe6100d24),
      borderRadius: BorderRadius.circular(40),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...switch (notice.kind) {
          NoticeKind.box => [
            _words('Penalty box', 26, color: _quiet, weight: FontWeight.w600),
            _words(notice.big, 132),
          ],
          NoticeKind.passed => const [
            Icon(Icons.south, size: 110, color: draftWarning),
          ],
          NoticeKind.card || NoticeKind.out => [
            Transform.rotate(
              angle: -0.12,
              child: Container(
                width: 100,
                height: 142,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _blue,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _words(notice.big, 30, weight: FontWeight.w700),
              ),
            ),
          ],
        },
        const SizedBox(height: 14),
        Text(
          notice.title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 42,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        for (final line in notice.lines)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              line,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 25, height: 1.2, color: _quiet),
            ),
          ),
        if (notice.alarm case final alarm?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _words(alarm, 26, color: _pink, weight: FontWeight.w600),
          ),
      ],
    ),
  );
}

/// The seconds left to get out of a draft zone, in a ring that empties.
class _Ring extends StatelessWidget {
  const _Ring({required this.seconds, required this.color});

  final int seconds;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 150,
    height: 150,
    decoration: const BoxDecoration(
      color: Color(0xe611132a),
      shape: BoxShape.circle,
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.square(
          dimension: 134,
          child: CircularProgressIndicator(
            value: seconds / Race.passTime,
            strokeWidth: 13,
            strokeCap: StrokeCap.round,
            color: color,
          ),
        ),
        _words('$seconds', 66),
      ],
    ),
  );
}

/// How the race went, big enough to read from the bike.
class TvRaceResult extends StatelessWidget {
  const TvRaceResult(this.result, {super.key});

  final RaceResult result;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 40),
        child: SizedBox(
          width: 760,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _words(
                result.headline,
                34,
                color: _quiet,
                weight: FontWeight.w600,
              ),
              if (result.place case final place?) ...[
                _words(place, 210),
                _words(result.of!, 34, color: _quiet, weight: FontWeight.w600),
              ],
              const SizedBox(height: 30),
              for (final (name, value) in [
                ...result.rows,
                if (result.total case final total?) ('Race time', total),
              ])
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: name == 'Race time'
                        ? const Color(0xff16322f)
                        : const Color(0xff1c1a38),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      width: 2,
                      color: name == 'Race time'
                          ? _green
                          : const Color(0xff3a3566),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _words(name, 32, weight: FontWeight.w500),
                      ),
                      _words(value, 38, weight: FontWeight.w700),
                    ],
                  ),
                ),
              if (result.remark case final remark?)
                Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: _words(
                    remark,
                    32,
                    color: _quiet,
                    weight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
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

/// The altitude profile in the colors of its steepness, as on the phone, faded
/// as far as the rider has come.
class _Profile extends CustomPainter {
  _Profile(this.track, this.distance, this.best);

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
          8 -
          (track.elevation(d) - track.lowest) / range * (size.height - 28),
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
    canvas.drawCircle(at(track.length), 10, Paint()..color = Colors.white);
    if (best case final best?) {
      canvas
        ..drawCircle(at(best), 13, Paint()..color = Colors.white)
        ..drawCircle(at(best), 10, Paint()..color = _ghost);
    }
    final me = at(distance);
    _youAreHere(canvas, me, (at(distance + track.length / 50) - me).direction);
  }

  @override
  bool shouldRepaint(_Profile old) =>
      old.distance != distance || old.best != best || old.track != track;
}

/// The next kilometre close up: how steep each hundred metres of it is.
class _NextKm extends CustomPainter {
  _NextKm(this.track, this.distance);

  final RouteTrack track;
  final double distance;

  void _say(Canvas canvas, String words, Offset at, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: words,
        style: TextStyle(
          fontFamily: 'Outfit',
          fontSize: size,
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
    _say(canvas, 'next 1 km', Offset(size.width / 2, -4), 20);
    final wide = size.width / 10;
    final tall = size.height - 50;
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
        Offset(n * wide + wide / 2, size.height - h - 25),
        21,
      );
    }
  }

  @override
  bool shouldRepaint(_NextKm old) =>
      old.distance != distance || old.track != track;
}

/// The route seen from above, as nothing but its shape.
class _Shape extends CustomPainter {
  _Shape(this.track, this.distance, this.others);

  final RouteTrack track;
  final double distance;
  final List<TvRider> others;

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

    for (final other in others) {
      final spot = at(other.distance);
      canvas
        ..drawCircle(spot, 9, Paint()..color = Colors.white)
        ..drawCircle(
          spot,
          6.5,
          Paint()..color = other.faded ? _ghost : Color(other.jersey),
        );
    }

    _youAreHere(
      canvas,
      at(distance),
      (at(distance + track.length / 40) - at(max(0, distance - 100))).direction,
    );
  }

  @override
  bool shouldRepaint(_Shape old) =>
      old.distance != distance || old.track != track || old.others != others;
}
