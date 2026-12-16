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
import '../tv/tv_bar.dart';
import '../tv/tv_link.dart';
import '../tv/tv_message.dart';
import '../weather/weather.dart';
import 'effort.dart';
import 'end_ride.dart';
import 'format.dart';
import 'link_status.dart';
import 'ride_art.dart';
import 'ride_controls.dart';
import 'rider_art.dart';
import 'riding_pose.dart';
import 'route_panels.dart';
import 'route_view.dart';
import 'weather_card.dart';

const _panel = Color(0xff11132a);
const _quiet = Color(0xffc9c6e8);
const _figures = [FontFeature.tabularFigures()];

/// A ride up a route: the road from behind the rider, the map, the profile and
/// the live numbers. The trainer's slope follows the route. Closes with the
/// [Ride] the rider saved, if any.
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
    this.weather,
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

  /// Where the weather at the route comes from; null rides without it.
  final WeatherSource? weather;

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

  /// The weather at the route as last heard, and whether the rider has
  /// switched it off.
  Weather? _weather;
  bool _weatherOff = false;
  Timer? _weatherTimer;

  Weather? get _felt => _weatherOff ? null : _weather;

  /// Where the ride is also shown, if anywhere, and what tells it.
  TvLink? _tv;
  Timer? _tvTimer;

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
    _tv = TvScope.of(context);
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
    _weatherTimer?.cancel();
    _tvTimer?.cancel();
    _tv?.endRide();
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
    // The ride records itself. Starting it sets the distance back to nothing.
    _recorder.start();
    _counted = 0;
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
    _askWeather();
    _tellTv();
  }

  /// Keeps the TV told about the ride. Without a TV this goes nowhere.
  void _tellTv() {
    final tv = _tv;
    if (tv == null) return;
    tv.startRide(
      TvRideStart.of(
        widget.route.name,
        _track,
        rider: _choice.look,
        jersey: _choice.jersey ?? riderLook(_choice.look).jersey,
      ),
    );
    void tell() => tv.update(
      TvRideNow(
        distance: _ride!.distance,
        seconds: _ride!.time,
        speed: _ride!.finished ? 0 : (trainer.speed.value ?? 0),
        paused: trainer.paused.value,
        watts: trainer.power.value,
        heart: widget.heartRate.bpm.value,
        cadence: trainer.cadence.value,
        ftp: _ftp,
        maxHeartRate: _maxHeartRate,
        pose: _pose.pose.name,
        weather: _felt,
        news: _news.value,
        chase: _chaseWords(),
        trouble: _trouble(),
        others: [
          for (final other in _motion.others)
            (
              look: other.look,
              jersey: other.jersey.toARGB32(),
              lane: other.lane,
              tag: other.tag,
              faded: other.faded,
              distance: other.distance,
            ),
        ],
      ),
    );
    tell();
    _tvTimer = Timer.periodic(const Duration(milliseconds: 250), (_) => tell());
  }

  List<String> _chaseWords() {
    final ride = _ride!;
    final behind = ride.behind?.round();
    final next = ride.next;
    return [
      if (behind != null)
        behind > 0
            ? '▼ $behind s behind your best'
            : '▲ ${-behind} s ahead of your best',
      next == null
          ? 'You lead the others'
          : '${next.name} ${(next.distance - ride.distance).round()} m ahead',
    ];
  }

  String? _trouble() => trainer.reconnecting.value
      ? 'Trainer lost. Start pedaling.'
      : trainer.problem.value ?? _recorder.problem.value;

  /// Asks for the weather where the route starts, and again every while.
  Future<void> _askWeather() async {
    final source = widget.weather;
    final place = _track.place;
    if (source == null || place == null) return;
    Weather? heard;
    try {
      heard = await source(place.lat, place.lon);
    } catch (error) {
      debugPrint('Asking for the weather failed: $error');
    }
    if (!mounted) return;
    if (heard != null) {
      setState(() => _weather = heard);
      _followWind();
    }
    // Without an answer it is worth asking again soon.
    _weatherTimer = Timer(
      Duration(minutes: heard == null ? 1 : 15),
      _askWeather,
    );
  }

  /// Gives the trainer the wind met on the road under the wheels.
  void _followWind() {
    final ride = _ride;
    if (ride == null || _ending) return;
    final weather = ride.finished ? null : _felt;
    trainer.setHeadwind(
      weather == null
          ? 0
          : weather.against(_track.heading(ride.distance)) * Weather.atRider,
    );
  }

  void _onPause() => _movedAt = null;

  /// The trainer says how far the wheel has gone; the route goes that far on.
  void _onDistance() {
    final total = trainer.distanceMeters.value;
    final meters = total - _counted;
    _counted = total;
    final ride = _ride;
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
    _followWind();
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

  Future<void> _confirmEnd() async {
    if (_ending) return;
    _ending = true;
    final end = await endRide(
      context,
      recorder: _recorder,
      store: widget.store,
    );
    if (end == null) {
      _ending = false;
      return;
    }
    // Only a ride that was saved can become the one to chase.
    if (end.kept != null) await _keepBest();
    _tvTimer?.cancel();
    _tv?.endRide(TvRideEnd.of(end.kept));
    await trainer.disconnect();
    if (mounted) Navigator.of(context).pop<Ride>(end.kept);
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
                onEnd: _confirmEnd,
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
                weather: _felt,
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
      ValueListenableBuilder(
        valueListenable: trainer.paused,
        builder: (context, paused, _) =>
            paused ? PausedSign(trainer: trainer) : const SizedBox.shrink(),
      ),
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
      Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 8,
                // The card gives way on a narrow screen.
                children: [
                  Flexible(child: _weatherCard()),
                  _movement(),
                ],
              ),
            ),
            LinkStatus(trainer: trainer, recorder: _recorder),
          ],
        ),
      ),
    ],
  );

  Widget _weatherCard() => ValueListenableBuilder(
    valueListenable: _figuresChanged,
    builder: (context, _, _) {
      final weather = _weather;
      if (weather == null) return const SizedBox.shrink();
      return WeatherCard(
        weather: weather,
        heading: _track.heading(_ride!.distance),
        off: _weatherOff,
        onTap: () {
          setState(() => _weatherOff = !_weatherOff);
          _followWind();
          _figuresChanged.value++;
        },
      );
    },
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
