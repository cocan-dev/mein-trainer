/// A ride as the TV shows it: the road over the whole screen, the route on the
/// left and the rider's own numbers on the right.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../routes/race.dart';
import '../routes/race_face.dart';
import '../routes/route_track.dart';
import '../ui/effort.dart';
import '../ui/format.dart';
import '../ui/cheer_view.dart';
import '../ui/peeking_goat.dart';
import '../ui/race_overlays.dart';
import '../ui/ride_art.dart';
import '../ui/road_scene.dart';
import '../ui/route_sketches.dart';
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
    required this.watts,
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

  /// The power as the phone last told it, without waiting for the figures.
  final ValueListenable<int?> watts;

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

  /// The shading never changes, so it is drawn once and kept.
  final _shades = SnapshotController(allowSnapshotting: true);

  /// Room around kept words for their shadows, which reach beyond them.
  static const _bleed = 16.0;

  /// Words and shadows change once a second, so they are drawn once and kept as
  /// pictures over the moving road. Drawing them anew every time is more than a
  /// TV can do. Each piece is its own picture, as small as it can be and drawn
  /// anew at its own moment, so that the second does not bring one big pause.
  List<Widget> _still(List<Widget> pieces) => [
    for (var i = 0; i < pieces.length; i++) _keep(pieces[i], i),
  ];

  /// Room is made only on the sides a piece is fixed to the screen by, so that it
  /// has the space it had before.
  Widget _keep(Widget piece, int at) {
    final delay = Duration(milliseconds: at % 5 * 100);
    Widget kept(Widget child, EdgeInsets room) => _Kept(
      delay: delay,
      child: Padding(padding: room, child: child),
    );
    double? out(double? side) => side == null ? null : side - _bleed;
    double? room(double? side) => side == null ? 0 : _bleed;
    return switch (piece) {
      Positioned(:final child) => () {
        final l = room(piece.left), t = room(piece.top);
        final r = room(piece.right), b = room(piece.bottom);
        return Positioned(
          left: out(piece.left),
          top: out(piece.top),
          right: out(piece.right),
          bottom: out(piece.bottom),
          width: piece.width == null ? null : piece.width! + (l! + r!),
          height: piece.height == null ? null : piece.height! + (t! + b!),
          child: kept(child, EdgeInsets.fromLTRB(l!, t!, r!, b!)),
        );
      }(),
      Align(:final child?) => Align(
        alignment: piece.alignment,
        child: kept(
          // Tall pieces keep the whole screen to grow in.
          OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxWidth: 1280,
            maxHeight: 720,
            alignment: Alignment.topLeft,
            fit: OverflowBoxFit.deferToChild,
            child: child,
          ),
          const EdgeInsets.all(_bleed),
        ),
      ),
      _ => kept(piece, const EdgeInsets.all(_bleed)),
    };
  }

  @override
  void dispose() {
    _shades.dispose();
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
            // Under the figures, and on a layer of his own: they are kept as a
            // picture, and he moves.
            if (widget.connected && !now.paused)
              Positioned.fill(
                child: RepaintBoundary(
                  child: PeekingGoat(
                    power: widget.watts,
                    ftp: now.ftp,
                    tv: true,
                  ),
                ),
              ),
            // The coach speaks on a layer of his own too, for the same reason.
            if (widget.connected && !now.paused)
              Positioned.fill(
                child: RepaintBoundary(
                  child: CheerView(cheer: now.cheer, tv: true),
                ),
              ),
            Positioned.fill(
              child: SnapshotWidget(
                controller: _shades,
                autoresize: true,
                child: Stack(
                  children: [
                    for (final corner in const [
                      Alignment.topLeft,
                      Alignment.bottomLeft,
                      Alignment.bottomRight,
                    ])
                      Positioned.fill(child: _Shade(corner)),
                  ],
                ),
              ),
            ),
            ..._still([
              if (track != null)
                ..._route(track)
              else if (now.workout case final workout?)
                ..._workout(workout)
              else
                ..._free(),
              Positioned(right: _side, bottom: _edge, child: _you()),
            ]),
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
                    ? NextKmSketch(track, d)
                    : ProfileSketch(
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
        child: CustomPaint(
          painter: ShapeSketch(track, d, [
            for (final o in now.others)
              (distance: o.distance, color: o.faded ? _ghost : Color(o.jersey)),
          ]),
        ),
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

/// A piece of the figures kept as a picture. It is drawn anew [delay] after the
/// screen was built anew, and not before.
class _Kept extends StatefulWidget {
  const _Kept({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  final _picture = SnapshotController(allowSnapshotting: true);
  Timer? _later;

  @override
  void didUpdateWidget(_Kept old) {
    super.didUpdateWidget(old);
    _later?.cancel();
    if (widget.delay == Duration.zero) {
      _picture.clear();
    } else {
      _later = Timer(widget.delay, _picture.clear);
    }
  }

  @override
  void dispose() {
    _later?.cancel();
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _picture,
    autoresize: true,
    child: widget.child,
  );
}
