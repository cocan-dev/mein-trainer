/// The rider view on its own, with how fast it draws written over it: for
/// finding out what a phone can do before building on it.
///
///     flutter build apk --release -t tool/speed_test.dart \
///         --android-project-arg=idSuffix=speedtest
library;

import 'dart:math';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/ui/ride_art.dart';
import 'package:mein_trainer/ui/rider_art.dart';
import 'package:mein_trainer/ui/route_panels.dart';
import 'package:mein_trainer/ui/route_view.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'frame_stats.dart';

void main() {
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Outfit',
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: SpeedTestScreen(keepAwake: () => WakelockPlus.toggle(enable: true)),
    ),
  );
}

class SpeedTestScreen extends StatefulWidget {
  const SpeedTestScreen({super.key, this.keepAwake});

  final Future<void> Function()? keepAwake;

  @override
  State<SpeedTestScreen> createState() => _SpeedTestScreenState();
}

class _SpeedTestScreenState extends State<SpeedTestScreen>
    with SingleTickerProviderStateMixin {
  final _track = RouteTrack.demoClimb();
  final _motion = RideMotion()
    ..others.addAll([
      OtherRider(
        'w-climber',
        const Color(0xffc9d4ff),
        -1.25,
        'your best',
        faded: true,
      ),
      OtherRider('w-sprinter', const Color(0xffd8362f), 0.9, 'Lea'),
      OtherRider('m-rouleur', const Color(0xff7a4fd0), -0.7, 'Tom'),
      OtherRider('w-rouleur', const Color(0xffd8508f), 0.5, 'Ana'),
    ]);
  final _art = RideArt();
  late final _map = RouteMapImage(_track);
  var _seconds = 0.0;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Start on a steep stretch with the best ride just ahead.
  var _distance = 6100.0;
  var _pedals = 0.0;
  var _speed = 1;
  var _scenery = 1;

  /// The numbers around the view, changed ten times a second as on a ride.
  final _numbers = ValueNotifier(0);
  var _sinceNumbers = 0.0;

  /// Everything since the start, and the last few seconds.
  var _all = FrameStats();
  var _recent = FrameStats();
  var _shown = FrameStats();
  var _recentSince = Duration.zero;
  var _running = Duration.zero;
  Duration? _begun;
  var _refresh = 60.0;
  var _details = false;

  @override
  void initState() {
    super.initState();
    widget.keepAwake?.call();
    SchedulerBinding.instance.addTimingsCallback(_timed);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_timed);
    _ticker.dispose();
    _motion.dispose();
    _numbers.dispose();
    _art.dispose();
    _map.dispose();
    super.dispose();
  }

  void _timed(List<FrameTiming> timings) {
    final budget = 1000 / _refresh;
    for (final t in timings) {
      _all.add(t.buildDuration, t.rasterDuration, budget: budget);
      _recent.add(t.buildDuration, t.rasterDuration, budget: budget);
    }
  }

  void _tick(Duration elapsed) {
    final seconds = min(
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
      0.1,
    );
    _last = elapsed;
    _running = elapsed - (_begun ??= elapsed);
    final grade = _track.grade(_distance);
    _distance += max(7, 28 - 1.9 * grade) / 3.6 * seconds * _speed;
    if (_distance > _track.length - 400) _distance = 300;
    _pedals += seconds * (86 - grade) / 60;
    _seconds += seconds;
    // Every movement in turn, so that drawing each for the first time counts.
    final pose = Pose.values[_seconds ~/ 8 % Pose.values.length];
    // The others stay in sight, so there is always as much to draw.
    for (final (i, ahead) in const [25.0, 45.0, 90.0, 180.0].indexed) {
      _motion.others[i].distance = _distance + ahead;
    }
    _motion.move(
      distance: _distance,
      pedals: _pedals,
      pose: pose,
      clock: _seconds,
      speed: max(7, 28 - 1.9 * grade),
    );

    _sinceNumbers += seconds;
    if (_sinceNumbers >= 0.1) {
      _sinceNumbers = 0;
      _numbers.value++;
    }
    if (elapsed - _recentSince >= const Duration(seconds: 5)) {
      _recentSince = elapsed;
      _shown = _recent;
      _recent = FrameStats();
    }
  }

  void _restart(VoidCallback change) => setState(() {
    change();
    _all = FrameStats();
    _recent = FrameStats();
    _shown = FrameStats();
    _begun = null;
  });

  @override
  Widget build(BuildContext context) {
    _refresh = View.of(context).display.refreshRate;
    const panel = Color(0xff11132a);
    return Scaffold(
      backgroundColor: panel,
      body: SafeArea(
        child: Column(
          children: [
            ValueListenableBuilder(
              valueListenable: _numbers,
              builder: (_, _, _) => _Top(track: _track, distance: _distance),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRect(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: RouteViewPainter(
                          track: _track,
                          motion: _motion,
                          art: _art,
                          rider: 'w-climber',
                          jersey: Color(riderLook('w-climber').jersey),
                          scenery: _scenery,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    width: 108,
                    height: 136,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: RouteMapPainter(
                            map: _map,
                            motion: _motion,
                            follow: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: ValueListenableBuilder(
                      valueListenable: _numbers,
                      builder: (_, _, _) => _readout(),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 110,
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: RouteProfilePainter(
                    track: _track,
                    motion: _motion,
                    near: false,
                    repaint: _numbers,
                  ),
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: _numbers,
              builder: (_, _, _) =>
                  _Bottom(grade: _track.grade(_distance), time: _running),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                spacing: 8,
                children: [
                  _button(
                    'Scenery x$_scenery',
                    () => _restart(() => _scenery = _scenery == 1 ? 4 : 1),
                  ),
                  _button(
                    'Speed x$_speed',
                    () => _restart(() => _speed = _speed == 1 ? 8 : 1),
                  ),
                  _button('Start over', () => _restart(() {})),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed) => Expanded(
    child: FilledButton.tonal(
      onPressed: onPressed,
      child: Text(label, maxLines: 1, overflow: TextOverflow.fade),
    ),
  );

  /// Says in words whether the phone keeps up; a tap shows the figures.
  Widget _readout() {
    // Frames in the last five seconds, so that time spent out of sight does
    // not count against the phone.
    final rate = _shown.frames / 5;
    final smooth = _shown.latePercent < 1 && rate > _refresh * 0.9;
    String line(String name, FrameStats s) =>
        '$name  late ${s.latePercent.toStringAsFixed(1)} %\n'
        '  numbers ${s.build.toStringAsFixed(1)} '
        '(${s.buildSlow.toStringAsFixed(1)}) ms\n'
        '  drawing ${s.raster.toStringAsFixed(1)} '
        '(${s.rasterSlow.toStringAsFixed(1)}) ms';
    final (verdict, color) = _shown.frames == 0
        ? ('Measuring…', Colors.white)
        : smooth
        ? ('Smooth', const Color(0xff2fd39a))
        : ('Not smooth', const Color(0xffffa04d));
    const style = TextStyle(
      fontSize: 13,
      color: Colors.white,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return GestureDetector(
      onTap: () => setState(() => _details = !_details),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xee000000),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                verdict,
                style: style.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              Text(
                '${rate.round()} of ${_refresh.round()} pictures a second\n'
                '${_all.latePercent.toStringAsFixed(1)} % late '
                'in ${_clock(_running)}',
                style: style,
              ),
              if (_details)
                Text(
                  '${line('All', _all)}\n${line('Now', _shown)}',
                  style: style,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

const _big = TextStyle(
  fontSize: 36,
  fontWeight: FontWeight.w700,
  color: Colors.white,
  height: 1.1,
  fontFeatures: [FontFeature.tabularFigures()],
);
const _small = TextStyle(fontSize: 13, color: Color(0xffc9c6e8));

class _Top extends StatelessWidget {
  const _Top({required this.track, required this.distance});

  final RouteTrack track;
  final double distance;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '${track.grade(distance).round()}%',
          style: _big.copyWith(fontSize: 48, color: const Color(0xfff0862f)),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${((track.length - distance) / 1000).toStringAsFixed(1)} km left',
              style: const TextStyle(fontSize: 19, color: Colors.white),
            ),
            Text(
              '${track.ascentLeft(distance).round()} m to climb',
              style: _small,
            ),
          ],
        ),
      ],
    ),
  );
}

class _Bottom extends StatelessWidget {
  const _Bottom({required this.grade, required this.time});

  final double grade;
  final Duration time;

  @override
  Widget build(BuildContext context) {
    final wobble = sin(time.inMilliseconds / 700);
    Widget number(String value, String unit, [Color color = Colors.white]) =>
        Column(
          children: [
            Text(value, style: _big.copyWith(color: color)),
            Text(unit, style: _small),
          ],
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          number('${(205 + grade * 2 + wobble * 9).round()}', 'watts'),
          number(
            '${(136 + grade * 1.7 + wobble * 2).round()}',
            'bpm',
            const Color(0xffff8a80),
          ),
          number('${(86 - grade + wobble * 3).round()}', 'rpm'),
        ],
      ),
    );
  }
}
