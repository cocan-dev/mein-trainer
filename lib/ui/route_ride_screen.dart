import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import '../routes/route_ride.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import 'effort.dart';
import 'format.dart';
import 'link_status.dart';
import 'ride_art.dart';
import 'ride_controls.dart';
import 'rider_art.dart';
import 'riding_pose.dart';
import 'route_panels.dart';
import 'route_view.dart';
import 'summary_screen.dart';

const _panel = Color(0xff11132a);
const _quiet = Color(0xffc9c6e8);
const _figures = [FontFeature.tabularFigures()];

/// A ride up a route: the road from behind the rider, the map, the profile and
/// the live numbers. The trainer's slope follows the route. Closes with the
/// [Ride] that was still being recorded, if any.
class RouteRideScreen extends StatefulWidget {
  const RouteRideScreen({
    super.key,
    required this.route,
    required this.trainer,
    required this.heartRate,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
  });

  /// Where on the route a ride begins; more than zero only to look at a part of
  /// it in the preview.
  static double startAt = 0;

  final NamedRoute route;
  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;

  @override
  State<RouteRideScreen> createState() => _RouteRideScreenState();
}

class _RouteRideScreenState extends State<RouteRideScreen>
    with SingleTickerProviderStateMixin {
  TrainerController get trainer => widget.trainer;

  late final _recorder = RideRecorder(
    trainer,
    widget.store,
    heartRate: widget.heartRate.bpm,
  );
  late final _track = widget.route.track;
  late final _map = RouteMapImage(_track);
  final _art = RideArt();
  final _motion = RideMotion();
  final _pose = PoseHold();

  /// Ticks when the figures around the view need drawing again.
  final _figuresChanged = ValueNotifier(0);
  final _news = ValueNotifier<String?>(null);
  Timer? _newsTimer;

  RouteRide? _ride;
  RiderChoice _choice = const RiderChoice();
  int? _ftp;
  int? _maxHeartRate;

  Ticker? _ticker;
  Duration _tickedAt = Duration.zero;
  double _sinceFigures = 0;

  /// The trainer's distance when last looked at, and when that changed.
  double _counted = 0;
  DateTime? _movedAt;

  /// What is shown runs ahead smoothly between two words from the trainer.
  double _shown = 0;
  bool _ending = false;
  bool _near = false;
  bool _wholeMap = false;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    widget.keepAwake(true);
    _counted = trainer.distanceMeters.value;
    trainer.distanceMeters.addListener(_onDistance);
    trainer.paused.addListener(_onPause);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _ticker?.stop();
    } else {
      _ticker ??= createTicker(_tick);
      if (!_ticker!.isActive) {
        _tickedAt = Duration.zero;
        _ticker!.start();
      }
    }
  }

  @override
  void dispose() {
    trainer.distanceMeters.removeListener(_onDistance);
    trainer.paused.removeListener(_onPause);
    _newsTimer?.cancel();
    _ticker?.dispose();
    _recorder.dispose();
    _motion.dispose();
    _figuresChanged.dispose();
    _news.dispose();
    _art.dispose();
    _map.dispose();
    widget.keepAwake(false);
    super.dispose();
  }

  Future<T?> _read<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (error) {
      debugPrint('Reading the settings failed: $error');
      return null;
    }
  }

  Future<void> _load() async {
    final settings = widget.settings;
    final ftp = await _read(settings.readFtp);
    final profile = await _read(settings.readProfile);
    final choice = await _read(settings.readRider);
    final best = await _read(() => settings.readBest(widget.route.id));
    if (!mounted) return;
    final ride = RouteRide(
      _track,
      startAt: RouteRideScreen.startAt,
      // The rider, and about nine kilos of bike.
      massKg: (profile?.weightKg ?? 75) + 9,
      ftp: ftp,
      best: best ?? const [],
    );
    setState(() {
      _ride = ride;
      _ftp = ftp;
      _maxHeartRate = profile?.zoneMaxHeartRate;
      _choice = choice ?? _choice;
    });
    _shown = ride.distance;
    _motion.others.addAll([
      if (ride.ghost case final ghost?)
        OtherRider(
          _choice.look,
          const Color(0xffc9d4ff),
          -1.25,
          'your best',
          faded: true,
          distance: ghost,
        ),
      for (final rival in ride.rivals)
        OtherRider(
          rival.look,
          Color(riderLook(rival.look).jersey),
          rival.lane,
          rival.name,
          distance: rival.distance,
        ),
    ]);
    _motion.move(distance: _shown, pedals: 0);
    _followSlope();
  }

  void _onPause() => _movedAt = null;

  /// The trainer says how far the wheel has gone; the route goes that far on.
  void _onDistance() {
    final total = trainer.distanceMeters.value;
    final meters = total - _counted;
    _counted = total;
    final ride = _ride;
    // Starting a recording sets the total back to nothing.
    if (ride == null || meters <= 0) return;
    final now = trainer.now();
    final kmh = trainer.speed.value ?? 0;
    final since = _movedAt;
    final seconds = since == null
        ? (kmh > 0 ? meters / kmh * 3.6 : 0.0)
        : min(2.0, now.difference(since).inMicroseconds / 1e6);
    _movedAt = now;
    final news = ride.advance(meters, seconds);
    if (news != null) _announce(news);
    _followSlope();
    if (ride.finished) unawaited(_keepBest());
    if (_still) _show(0);
    _figuresChanged.value++;
  }

  /// Sets the trainer to the slope under the wheels.
  void _followSlope() {
    final ride = _ride!;
    final grade = ride.finished ? 0.0 : _track.grade(ride.distance);
    const step = TrainerController.slopeStep;
    final wanted = ((grade / step).round() * step).clamp(
      TrainerController.minSlope,
      TrainerController.maxSlope,
    );
    if (wanted != trainer.slope.value) trainer.setSlope(wanted);
  }

  void _announce(String news) {
    _news.value = news;
    _newsTimer?.cancel();
    _newsTimer = Timer(const Duration(seconds: 3), () => _news.value = null);
  }

  void _tick(Duration elapsed) {
    final dt = min((elapsed - _tickedAt).inMicroseconds / 1e6, 0.1);
    _tickedAt = elapsed;
    if (_ride == null) return;
    _show(dt);
    _sinceFigures += dt;
    if (_sinceFigures >= 0.1) {
      _sinceFigures = 0;
      _figuresChanged.value++;
    }
  }

  /// Moves everyone to where they are [dt] seconds on from the last picture.
  void _show(double dt) {
    final ride = _ride!;
    final kmh = trainer.speed.value ?? 0;
    final moving = !trainer.paused.value && kmh > 0 && !ride.finished;
    final ease = dt == 0 ? 1.0 : min(1.0, dt * 2);
    final since = _movedAt;
    final ahead = !moving || since == null || dt == 0
        ? 0.0
        : min(1.0, trainer.now().difference(since).inMicroseconds / 1e6);

    double follow(double shown, double at, double metresPerSecond) {
      final target = at + metresPerSecond * ahead;
      final next = shown + (moving ? metresPerSecond * dt : 0);
      return min(_track.length, next + (target - next) * ease);
    }

    _shown = follow(_shown, ride.distance, kmh / 3.6);
    var i = 0;
    for (final other in _motion.others) {
      if (other.faded) {
        other.distance += (ride.ghost! - other.distance) * ease;
      } else {
        final rival = ride.rivals[i++];
        other.distance = follow(
          other.distance,
          rival.distance,
          ride.speedOf(rival),
        );
      }
    }
    final rpm = moving ? (trainer.cadence.value ?? 0) : 0;
    final wanted = poseFor(
      watts: trainer.power.value ?? 0,
      rpm: trainer.cadence.value,
      kmh: moving ? kmh : 0,
      grade: _track.grade(_shown),
      ftp: _ftp,
    );
    final before = _pose.pose;
    final pose = _pose.follow(wanted, dt);
    // The name of the movement under the road changes with it.
    if (pose != before) _figuresChanged.value++;
    _motion.move(
      distance: _shown,
      pedals: _motion.pedals + rpm / 60 * dt,
      clock: _motion.clock + dt,
      speed: moving ? kmh : 0,
      pose: pose,
    );
  }

  /// Keeps this ride's times if it beat the best one.
  Future<void> _keepBest() async {
    final best = _ride?.newBest;
    if (best == null) return;
    try {
      await widget.settings.writeBest(widget.route.id, best);
    } catch (error) {
      debugPrint('Saving the best ride failed: $error');
    }
  }

  /// Ends the recording and asks what to do with it; the ride goes on.
  Future<void> _stopRecording() async {
    final ride = await _recorder.stop();
    if (ride == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
          discardOnLeave: true,
        ),
      ),
    );
  }

  Future<void> _confirmEnd() async {
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End ride?'),
        content: Text(
          _recorder.recording.value
              ? 'You will be asked whether to save the recording.'
              : 'Nothing is being recorded.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep riding'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End ride'),
          ),
        ],
      ),
    );
    if (end != true || !mounted || _ending) return;
    _ending = true;
    await _keepBest();
    final ride = await _recorder.stop();
    await trainer.disconnect();
    if (mounted) Navigator.of(context).pop<Ride>(ride);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      child: Scaffold(
        backgroundColor: _panel,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > box.maxHeight;
              final controls = RideControls(
                trainer: trainer,
                recorder: _recorder,
                onStop: _stopRecording,
                slopeButtons: false,
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: _view()),
                    SizedBox(
                      width: min(360, box.maxWidth * 0.45),
                      child: Column(
                        children: [
                          _top(),
                          Expanded(child: _profile()),
                          _numbers(),
                          controls,
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  _top(),
                  Expanded(child: _view()),
                  SizedBox(
                    height: (box.maxHeight * 0.15).clamp(96, 132),
                    child: _profile(),
                  ),
                  _numbers(),
                  controls,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The slope, the time and what is left.
  Widget _top() => SizedBox(
    height: 66,
    child: Row(
      children: [
        IconButton(
          tooltip: 'End ride',
          icon: const Icon(Icons.close),
          color: Colors.white,
          onPressed: _confirmEnd,
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _figuresChanged,
              trainer.slope,
              trainer.movingTime,
              _recorder.recording,
              trainer.paused,
            ]),
            builder: (context, _) {
              final ride = _ride;
              final distance = ride?.distance ?? 0;
              final slope = trainer.slope.value;
              final bend = _track.bends.where((b) => b > distance).firstOrNull;
              return Row(
                children: [
                  Expanded(
                    child: _fact(
                      '${slope.toStringAsFixed(1)}%',
                      bend != null && bend - distance < 300
                          ? 'bend in ${((bend - distance) / 10).round() * 10} m'
                          : 'slope',
                      size: 36,
                      color: gradeColor(slope),
                    ),
                  ),
                  Expanded(
                    child: _fact(
                      formatDuration(
                        Duration(seconds: (ride?.time ?? 0).floor()),
                      ),
                      !_recorder.recording.value
                          ? 'ride time'
                          : trainer.paused.value
                          ? 'paused'
                          : '● recording',
                    ),
                  ),
                  Expanded(
                    child: _fact(
                      '${((_track.length - distance) / 1000).toStringAsFixed(1)} km',
                      '${_track.ascentLeft(distance).round()} m to climb',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(width: 12),
      ],
    ),
  );

  Widget _fact(
    String value,
    String name, {
    double size = 24,
    Color color = Colors.white,
  }) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: size,
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: _figures,
          ),
        ),
        Text(name, style: const TextStyle(fontSize: 12, color: _quiet)),
      ],
    ),
  );

  /// The road, with the map, the chase and the news over it.
  Widget _view() => Stack(
    fit: StackFit.expand,
    children: [
      if (_ride == null)
        const Center(child: CircularProgressIndicator())
      else
        ClipRect(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: RouteViewPainter(
                track: _track,
                motion: _motion,
                art: _art,
                rider: _choice.look,
                jersey: Color(_choice.jersey ?? riderLook(_choice.look).jersey),
              ),
            ),
          ),
        ),
      Positioned(
        right: 8,
        top: 8,
        width: 108,
        height: 136,
        child: Semantics(
          button: true,
          label: _wholeMap ? 'Map of the whole route' : 'Map around you',
          child: GestureDetector(
            onTap: () => setState(() => _wholeMap = !_wholeMap),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RouteMapPainter(
                    map: _map,
                    motion: _motion,
                    follow: !_wholeMap,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(left: 8, top: 8, right: 124, child: _chase()),
      Positioned(
        left: 8,
        right: 8,
        top: 156,
        child: IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: _news,
            builder: (context, news, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: news == null
                  ? const SizedBox.shrink()
                  : Text(
                      news,
                      key: ValueKey(news),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        shadows: [Shadow(offset: Offset(0, 2), blurRadius: 10)],
                      ),
                    ),
            ),
          ),
        ),
      ),
      Positioned(right: 8, bottom: 8, child: _movement()),
      Align(
        alignment: Alignment.bottomCenter,
        child: LinkStatus(trainer: trainer, recorder: _recorder),
      ),
    ],
  );

  /// What the drawn rider is doing, in words.
  Widget _movement() => ValueListenableBuilder(
    valueListenable: _figuresChanged,
    builder: (context, _, _) => _ride == null
        ? const SizedBox.shrink()
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xee11132a),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _pose.pose.label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
  );

  /// How the ride compares with the best one, and who is next to be caught.
  Widget _chase() => Align(
    alignment: Alignment.topLeft,
    child: ValueListenableBuilder(
      valueListenable: _figuresChanged,
      builder: (context, _, _) {
        final ride = _ride;
        if (ride == null) return const SizedBox.shrink();
        final behind = ride.behind?.round();
        final next = ride.next;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xee11132a),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (behind != null)
                Text(
                  behind > 0 ? '▼ $behind s behind' : '▲ ${-behind} s ahead',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: behind > 0
                        ? const Color(0xffff8a80)
                        : const Color(0xff2fd39a),
                    fontFeatures: _figures,
                  ),
                ),
              Text(
                behind != null
                    ? 'of your best ride'
                    : ride.best.isEmpty
                    ? 'no best ride yet'
                    : 'past your best ride',
                style: const TextStyle(fontSize: 12, color: _quiet),
              ),
              Text(
                next == null
                    ? 'You lead the others'
                    : '${next.name} ${(next.distance - ride.distance).round()} m ahead',
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.white,
                  fontFeatures: _figures,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _profile() => Semantics(
    button: true,
    label: _near ? 'The next kilometre' : 'The whole climb',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _near = !_near),
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: RouteProfilePainter(
            track: _track,
            motion: _motion,
            near: _near,
            repaint: _figuresChanged,
          ),
        ),
      ),
    ),
  );

  Widget _numbers() {
    Widget number<T>(
      String name,
      ValueNotifier<T> value,
      String Function(T) format, {
      Color Function(T)? color,
      double size = 30,
      int flex = 1,
    }) => Expanded(
      flex: flex,
      child: Semantics(
        container: true,
        label: name,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                height: 46,
                child: Center(
                  widthFactor: 1,
                  child: ValueListenableBuilder(
                    valueListenable: value,
                    builder: (_, v, _) => Text(
                      format(v),
                      style: TextStyle(
                        color: color?.call(v) ?? Colors.white,
                        fontSize: size,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        fontFeatures: _figures,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Text(name, style: const TextStyle(fontSize: 12, color: _quiet)),
          ],
        ),
      ),
    );

    final ftp = _ftp;
    final maxHeartRate = _maxHeartRate;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
      child: Row(
        children: [
          number<int?>(
            'watts',
            trainer.power,
            (v) => v?.toString() ?? '–',
            color: (v) => v == null || ftp == null
                ? Colors.white
                : powerZone(v, ftp).color,
            size: 42,
            flex: 3,
          ),
          number<int?>(
            'heart bpm',
            widget.heartRate.bpm,
            (v) => v?.toString() ?? '–',
            color: (v) => v == null || maxHeartRate == null
                ? Colors.white
                : heartZone(v, maxHeartRate).color,
            flex: 2,
          ),
          number<int?>(
            'cadence',
            trainer.cadence,
            (v) => v?.toString() ?? '–',
            flex: 2,
          ),
          number<double?>(
            'km/h',
            trainer.speed,
            (v) => v == null ? '–' : v.toStringAsFixed(1),
            flex: 2,
          ),
        ],
      ),
    );
  }
}
