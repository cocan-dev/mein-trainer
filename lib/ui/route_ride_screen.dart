import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import '../routes/race.dart';
import '../routes/race_face.dart';
import '../routes/route_ride.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import '../sound/sound_director.dart';
import '../sound/sound_scope.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_link.dart';
import '../tv/tv_message.dart';
import '../weather/weather.dart';
import 'cheer_view.dart';
import 'coach.dart';
import 'effort.dart';
import 'end_ride.dart';
import 'format.dart';
import 'link_status.dart';
import 'race_overlays.dart';
import 'ride_art.dart';
import 'ride_controls.dart';
import 'peeking_goat.dart';
import 'ride_hud.dart';
import 'rider_art.dart';
import 'riding_pose.dart';
import 'route_panels.dart';
import 'route_sketches.dart';
import 'route_view.dart';
import 'weather_card.dart';

const _panel = Color(0xff11132a);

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
    this.race,
    this.buildRace,
  });

  /// The rules to race by; null is an ordinary ride.
  final RaceRules? race;

  /// Lines up a race of its own, for tests and the preview.
  final Race Function(RaceRules rules)? buildRace;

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
    label: (
      kind: RideKind.route,
      name: widget.race == null
          ? widget.route.name
          : 'Race · ${widget.route.name}',
    ),
  );
  late final _track = widget.route.track;
  late final _map = RouteMapImage(_track);
  final _art = RideArt();
  final _motion = RideMotion();
  final _pose = PoseHold();
  final _coach = Coach();

  /// What the coach is saying, if anything.
  final _cheer = ValueNotifier<Cheer?>(null);

  /// Ticks when the figures around the view need drawing again.
  final _figuresChanged = ValueNotifier(0);
  final _news = ValueNotifier<String?>(null);
  Timer? _newsTimer;

  RouteRide? _ride;

  /// The same ride, when it is a race.
  Race? get _race => switch (_ride) {
    final Race race => race,
    _ => null,
  };

  /// A race runs on by the clock, whether the rider pedals or not.
  Timer? _raceTimer;
  DateTime? _racedAt;

  /// When the trainer last said that the rider had moved.
  DateTime? _heardAt;

  /// What the race has to say, on this screen and on the TV.
  RaceTeller? _teller;

  /// The draft zone as last drawn, which changes over gently.
  Rival? _zoneOf;
  Color _zoneColor = draftClear;
  double _zoneStrength = 0;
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

  /// What the rider hears from this phone, and how often it is looked at.
  SoundCenter? _soundCenter;
  SoundDirector? _sound;
  Timer? _soundTimer;

  Ticker? _ticker;
  Duration _tickedAt = Duration.zero;
  double _sinceFigures = 0;

  /// The trainer's distance when last looked at, and when that changed.
  double _counted = 0;
  DateTime? _movedAt;

  /// The ride and the time shown for it, which never goes back.
  Object? _clockOf;
  double _clock = 0;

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
    final center = SoundScope.of(context);
    if (center != _soundCenter) {
      _sound?.hush();
      _soundCenter = center;
      _sound = center == null
          ? null
          : SoundDirector(center.out, settings: () => center.settings.value);
    }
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
    _raceTimer?.cancel();
    _teller?.dispose();
    _weatherTimer?.cancel();
    _tvTimer?.cancel();
    _soundTimer?.cancel();
    _sound?.hush();
    _tv?.endRide();
    _ticker?.dispose();
    _recorder.dispose();
    _motion.dispose();
    _figuresChanged.dispose();
    _news.dispose();
    _cheer.dispose();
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
    // The rider, and about nine kilos of bike.
    final massKg = (profile?.weightKg ?? 75) + 9;
    final ride = switch (widget.race) {
      null => RouteRide(
        _track,
        startAt: RouteRideScreen.startAt,
        massKg: massKg,
        ftp: ftp,
        best: best ?? const [],
      ),
      final rules =>
        widget.buildRace?.call(rules) ??
            Race(
              _track,
              rules,
              startAt: RouteRideScreen.startAt,
              massKg: massKg,
              rivals: raceField(ftp: ftp, startAt: RouteRideScreen.startAt),
            ),
    };
    if (ride is Race) {
      _teller = RaceTeller(ride, _figuresChanged);
      _raceTimer = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _raceOn(),
      );
    }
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
          -0.35,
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
    _soundTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _hear(0.25),
    );
  }

  /// Makes the sound of the ride, if this phone is the one to make it: the
  /// TV does when it is connected, unless the rider wants it here.
  void _hear(double dt) {
    final sound = _sound, center = _soundCenter, ride = _ride;
    if (sound == null || center == null || ride == null) return;
    final connected = _tv?.status.value == TvStatus.connected;
    if (!center.settings.value.phonePlays(tvConnected: connected)) {
      sound.hush();
      return;
    }
    final race = _race;
    final weather = _felt;
    final paused = trainer.paused.value;
    sound.update(
      SoundScene(
        kmh: paused ? 0 : trainer.speed.value ?? 0,
        grade: _track.grade(ride.distance),
        tucked: _pose.pose == Pose.tucked,
        sky: weather?.sky,
        strength: weather?.strength ?? 1,
        night: weather?.night ?? false,
        progress: _track.length <= 0
            ? 0
            : (ride.distance / _track.length).clamp(0.0, 1.0),
        riding: !paused && !ride.finished && race?.serving == null,
        gaps: {
          for (final rival in ride.rivals)
            rival.name: rival.distance - ride.distance,
        },
        words: _cheer.value?.text,
      ),
      dt,
    );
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
        sound: _soundCenter?.settings.value.toText(),
      ),
    );
    void tell() => tv.update(_tvNow());
    tell();
    _tvTimer = Timer.periodic(const Duration(milliseconds: 250), (_) => tell());
  }

  TvRideNow _tvNow() {
    final ride = _ride!;
    final race = _race;
    final kmh = trainer.speed.value ?? 0;
    final stopped =
        trainer.paused.value || ride.finished || race?.serving != null;
    // Everybody as this screen draws them, so that the gaps are the same on
    // the TV. With the app out of sight nothing is drawn.
    final drawing = _ticker?.isTicking ?? false;
    var i = 0;
    final others = <TvRider>[];
    for (final other in _motion.others) {
      final rival = other.faded ? null : ride.rivals[i++];
      others.add((
        look: other.look,
        jersey: other.jersey.toARGB32(),
        lane: other.lane,
        tag: other.tag,
        faded: other.faded,
        distance: drawing || rival == null ? other.distance : rival.distance,
        speed: rival == null
            ? (stopped ? 0 : kmh)
            : trainer.paused.value || ride.finished
            ? 0
            : ride.speedOf(rival) * 3.6,
      ));
    }
    final zone = _motion.zone;
    return TvRideNow(
      distance: drawing ? _shown : ride.distance,
      seconds: _rideTime,
      speed: stopped ? 0 : kmh,
      paused: trainer.paused.value,
      slope: trainer.slope.value,
      recording: _recorder.recording.value,
      near: _near,
      race: _teller?.face,
      zone: zone == null || race == null
          ? null
          : (
              of: _motion.others.indexOf(zone.of),
              color: _zoneTarget,
              strength: race.draft == null ? 0.26 : 0.5,
            ),
      box: race == null ? null : _motion.box,
      watts: trainer.power.value,
      heart: widget.heartRate.bpm.value,
      cadence: trainer.cadence.value,
      ftp: _ftp,
      maxHeartRate: _maxHeartRate,
      pose: _pose.pose.name,
      weather: _felt,
      news: _news.value,
      cheer: _cheer.value,
      chase: _chaseWords(),
      trouble: _trouble(),
      others: others,
    );
  }

  int get _zoneTarget => draftColor(_race?.draft).toARGB32();

  List<String> _chaseWords() {
    final ride = _ride!;
    if (ride is Race) {
      return [
        '${ordinal(ride.place)} of ${ride.riders}',
        if (ride.draft case final draft?) 'Drafting · ${draft.left.ceil()} s',
      ];
    }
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
    var wind = weather == null
        ? 0.0
        : weather.against(_track.heading(ride.distance)) * Weather.atRider;
    // Sitting behind somebody takes some of the air away, more when closer.
    if (_race?.draft case final draft?) {
      wind -= 4 + 8 * (1 - draft.gap / Race.zone);
    }
    trainer.setHeadwind(wind);
  }

  void _onPause() => _movedAt = null;

  /// The time of the ride as shown. The ride itself moves on in lumps, whenever
  /// the trainer says how far the wheel went, about every second and a quarter.
  /// Between two lumps the clock runs on by itself, so that it ticks second by
  /// second here and on the TV.
  double get _rideTime {
    final ride = _ride;
    if (ride == null) return 0;
    if (!identical(_clockOf, ride)) {
      _clockOf = ride;
      _clock = 0;
    }
    var time = ride.time;
    final since = _movedAt;
    final running =
        since != null &&
        !trainer.paused.value &&
        (trainer.speed.value ?? 0) > 0 &&
        !ride.finished &&
        _race?.serving == null;
    if (running) {
      time += min(1.5, trainer.now().difference(since).inMicroseconds / 1e6);
    }
    return _clock = max(_clock, time);
  }

  /// The trainer says how far the wheel has gone; the route goes that far on.
  void _onDistance() {
    if (_race != null) {
      _heardAt = trainer.now();
      _raceStep();
      return;
    }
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

  /// While the trainer reports movement, the race moves on with each report,
  /// so that everybody is moved at the same moment and the gaps between them
  /// hold still. Only when it goes quiet does the clock move the race on.
  void _raceOn() {
    final heard = _heardAt;
    if (heard != null &&
        trainer.now().difference(heard) < const Duration(milliseconds: 1200)) {
      return;
    }
    _raceStep();
  }

  /// Moves a race on by the time that has passed and the road covered in it.
  void _raceStep() {
    final race = _race!;
    final total = trainer.distanceMeters.value;
    if (trainer.paused.value || _ending) {
      _racedAt = null;
      _counted = total;
      return;
    }
    final now = trainer.now();
    final since = _racedAt;
    _racedAt = now;
    final meters = total - _counted;
    _counted = total;
    final seconds = since == null
        ? 0.0
        : min(2.0, now.difference(since).inMicroseconds / 1e6);
    final before = race.time;
    final news = race.advance(meters, seconds);
    if (race.time == before) return;
    _movedAt = now;
    if (news != null) _announce(news);
    _followSlope();
    if (_still) _show(0);
    _figuresChanged.value++;
    if (race.finished) {
      _raceTimer?.cancel();
      setState(() {});
    }
  }

  /// Sets the trainer to the slope under the wheels.
  void _followSlope() {
    final ride = _ride!;
    // In the penalty box the pedals should be as light as they get.
    final grade = ride.finished || _race?.serving != null
        ? 0.0
        : _track.grade(ride.distance);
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
    final race = _race;
    final moving =
        !trainer.paused.value &&
        kmh > 0 &&
        !ride.finished &&
        race?.serving == null;
    // In a race the others ride on while this rider stands.
    final othersMove = race == null
        ? moving
        : !trainer.paused.value && race.time > 0 && !ride.finished;
    final ease = dt == 0 ? 1.0 : min(1.0, dt * 2);
    final since = _movedAt;
    final ahead = !othersMove || since == null || dt == 0
        ? 0.0
        : min(1.0, trainer.now().difference(since).inMicroseconds / 1e6);

    double follow(double shown, double at, double metresPerSecond, bool going) {
      final target = at + (going ? metresPerSecond * ahead : 0);
      final next = shown + (going ? metresPerSecond * dt : 0);
      return min(_track.length, next + (target - next) * ease);
    }

    _shown = follow(_shown, ride.distance, kmh / 3.6, moving);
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
          othersMove,
        );
      }
    }
    if (race != null) _showRace(race, dt);
    final rpm = moving ? (trainer.cadence.value ?? 0) : 0;
    final wanted = poseFor(
      watts: trainer.power.value ?? 0,
      rpm: trainer.cadence.value,
      kmh: moving ? kmh : 0,
      grade: _track.grade(_shown),
      ftp: _ftp,
    );
    final pose = _pose.follow(wanted, dt);
    _cheer.value = _coach.follow(
      RideState(
        running:
            !trainer.paused.value && !ride.finished && race?.serving == null,
        pedaling: isPedaling(
          watts: trainer.power.value ?? 0,
          rpm: trainer.cadence.value,
        ),
        kmh: kmh,
        grade: _track.grade(_shown),
        done: _shown / _track.length,
        left: _track.length - _shown,
      ),
      dt,
    );
    _motion.move(
      distance: _shown,
      pedals: _motion.pedals + rpm / 60 * dt,
      clock: _motion.clock + dt,
      speed: moving ? kmh : 0,
      pose: pose,
    );
  }

  /// Tells the road view whose zone to paint and where the box stands.
  void _showRace(Race race, double dt) {
    _motion.box = race.serving != null ? race.distance + 4 : race.nextBox;
    _motion.zone = null;
    if (race.out || race.finished || race.serving != null) return;
    final draft = race.draft;
    var of = draft?.rival;
    if (of == null) {
      final next = race.next;
      if (next != null && next.distance - race.distance < 60) of = next;
    }
    if (of == null) {
      _zoneOf = null;
      return;
    }
    final color = draftColor(draft);
    final strength = draft == null ? 0.26 : 0.5;
    if (of != _zoneOf) {
      // Somebody else's zone comes up out of nothing.
      _zoneOf = of;
      _zoneColor = color;
      _zoneStrength = 0;
    }
    final step = dt == 0 ? 1.0 : min(1.0, dt * 4);
    _zoneColor = Color.lerp(_zoneColor, color, step)!;
    _zoneStrength += (strength - _zoneStrength) * step;
    _motion.zone = (
      of: _motion.others[race.rivals.indexOf(of)],
      length: Race.zone,
      color: _zoneColor,
      strength: _zoneStrength,
    );
  }

  /// Keeps this ride's times if it beat the best one.
  Future<void> _keepBest() async {
    if (_race != null) return;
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
        body: Stack(
          fit: StackFit.expand,
          children: [
            _riding(),
            if (_race case final race? when race.finished)
              RaceResults(race: race, onDone: _confirmEnd),
          ],
        ),
      ),
    );
  }

  Widget _riding() => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final wide = size.width > size.height;
      final s = hudScale(size);
      final race = _race;
      return Stack(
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
                    jersey: Color(
                      _choice.jersey ?? riderLook(_choice.look).jersey,
                    ),
                    weather: _felt,
                    horizonAt: wide ? 0.36 : 0.31,
                    focalAt: wide ? 0.72 : 0.57,
                  ),
                ),
              ),
            ),
          const HudShade(),
          // Under the numbers, so he never hides one.
          ValueListenableBuilder(
            valueListenable: trainer.paused,
            builder: (context, paused, _) => paused
                ? const SizedBox.shrink()
                : PeekingGoat(power: trainer.power, ftp: _ftp),
          ),
          if (race != null) RaceOverlay(teller: _teller!),
          _newsLine(size, s),
          ValueListenableBuilder(
            valueListenable: trainer.paused,
            builder: (context, paused, _) => paused
                ? PausedLayer(trainer: trainer, onEnd: _confirmEnd)
                : HudLayout(
                    lead: _lead(s),
                    corner: _corner(s),
                    numbers: _numbers(s, wide),
                    foot: wide
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [_slopeFigure(s), _profile(s, wide)],
                          )
                        : _profile(s, wide),
                    cheer: ValueListenableBuilder(
                      valueListenable: _cheer,
                      builder: (context, cheer, _) =>
                          CheerSpot(cheer: cheer, scale: s),
                    ),
                  ),
          ),
          SafeArea(
            child: Align(
              alignment: wide ? Alignment.topCenter : const Alignment(0, -0.42),
              child: LinkStatus(trainer: trainer, recorder: _recorder),
            ),
          ),
        ],
      );
    },
  );

  Widget _newsLine(Size size, double s) => Positioned(
    left: 12,
    right: 12,
    top: size.height * 0.26,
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
                  style: hudStyle(26 * s),
                ),
        ),
      ),
    ),
  );

  /// The way out, and the route from above. A tap on the route changes between
  /// its shape and the map around the rider.
  Widget _corner(double s) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 6 * s,
    children: [
      HudKey(
        label: 'End ride',
        icon: Icons.close,
        size: 46 * s,
        onPressed: _confirmEnd,
      ),
      if (_race == null)
        Semantics(
          button: true,
          label: _wholeMap ? 'Map around you' : 'Shape of the route',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _wholeMap = !_wholeMap),
            child: SizedBox(
              width: 84 * s,
              height: 112 * s,
              child: RepaintBoundary(
                child: _wholeMap
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(16 * s),
                        child: Opacity(
                          opacity: 0.85,
                          child: CustomPaint(
                            painter: RouteMapPainter(
                              map: _map,
                              motion: _motion,
                              follow: true,
                            ),
                          ),
                        ),
                      )
                    : ValueListenableBuilder(
                        valueListenable: _figuresChanged,
                        builder: (context, _, _) => CustomPaint(
                          painter: ShapeSketch(_track, _motion.distance, [
                            for (final other in _motion.others)
                              (
                                distance: other.distance,
                                color: other.faded
                                    ? const Color(0xff8f9bd0)
                                    : other.jersey,
                              ),
                          ], scale: 0.48 * s),
                        ),
                      ),
              ),
            ),
          ),
        ),
    ],
  );

  /// How far is left, how long it has been, and how it stands.
  Widget _lead(double s) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      IgnorePointer(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _figuresChanged,
            trainer.movingTime,
            _recorder.recording,
            ?_teller,
          ]),
          builder: (context, _) {
            final ride = _ride;
            final distance = ride?.distance ?? 0;
            final done = distance / _track.length;
            final climb = _track.ascentLeft(distance).round();
            final time = formatDuration(Duration(seconds: _rideTime.floor()));
            final quiet = hudStyle(
              13 * s,
              color: hudQuiet,
              weight: FontWeight.w600,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: ((_track.length - distance) / 1000).toStringAsFixed(
                      1,
                    ),
                    children: [
                      TextSpan(
                        text: ' km',
                        style: hudStyle(22 * s, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                  style: hudStyle(64 * s).copyWith(letterSpacing: -s),
                ),
                Text(
                  [
                    _track.isClimb ? 'to the summit' : 'to the finish',
                    if (climb >= 10) '$climb m to climb',
                  ].join('  ·  '),
                  style: hudStyle(
                    14 * s,
                    color: hudQuiet,
                    weight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 9 * s),
                SizedBox(
                  width: 170 * s,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: done,
                      minHeight: 6 * s,
                      color: hudGreen,
                      backgroundColor: const Color(0x38ffffff),
                    ),
                  ),
                ),
                SizedBox(height: 7 * s),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6 * s,
                  children: [
                    if (_recorder.recording.value)
                      Icon(
                        Icons.fiber_manual_record,
                        size: 12 * s,
                        color: hudRed,
                        semanticLabel: 'Recording',
                      ),
                    Text(
                      '${(done * 100).round()}% done  ·  $time'
                      '${ride is Race ? ' race' : ''}',
                      style: quiet,
                    ),
                  ],
                ),
                SizedBox(height: 9 * s),
                if (ride is Race)
                  ..._standing(s)
                else if (ride != null)
                  ..._chase(ride, s),
              ],
            );
          },
        ),
      ),
      if (_race == null) _weatherLine(s),
    ],
  );

  /// Where the rider lies in a race, and the time they still have to sit out.
  List<Widget> _standing(double s) {
    final face = _teller!.face;
    return [
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 8 * s,
        children: [
          Text(face.place, style: hudStyle(38 * s)),
          Text(
            'of ${face.riders}',
            style: hudStyle(18 * s, color: hudQuiet, weight: FontWeight.w600),
          ),
        ],
      ),
      if (face.owed case final owed?)
        Container(
          margin: EdgeInsets.only(top: 6 * s),
          padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 7 * s),
          decoration: BoxDecoration(
            color: const Color(0xff2f63e6),
            borderRadius: BorderRadius.circular(12 * s),
          ),
          child: Text(owed, style: hudStyle(14 * s, weight: FontWeight.w600)),
        ),
    ];
  }

  /// How the ride compares with the best one, and who is next to be caught.
  List<Widget> _chase(RouteRide ride, double s) {
    final behind = ride.behind?.round();
    final next = ride.next;
    return [
      if (behind != null)
        Padding(
          padding: EdgeInsets.only(bottom: 4 * s),
          child: Text(
            behind > 0
                ? '▼ $behind s behind your best'
                : '▲ ${-behind} s ahead of your best',
            style: hudStyle(
              16 * s,
              weight: FontWeight.w700,
              color: behind > 0 ? const Color(0xffff8f8f) : hudGreen,
            ),
          ),
        ),
      Text(
        next == null
            ? 'You lead the others'
            : '${next.name} ${(next.distance - ride.distance).round()} m ahead',
        style: hudStyle(16 * s, weight: FontWeight.w700),
      ),
    ];
  }

  Widget _weatherLine(double s) => ValueListenableBuilder(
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

  /// The altitude profile. A tap changes to the next kilometre, here and on
  /// the TV.
  Widget _profile(double s, bool wide) => Semantics(
    button: true,
    label: _near ? 'The next kilometre' : 'The whole route',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _near = !_near),
      child: SizedBox(
        height: (_near ? 76 : 54) * s,
        width: double.infinity,
        child: RepaintBoundary(
          child: ValueListenableBuilder(
            valueListenable: _figuresChanged,
            builder: (context, _, _) => CustomPaint(
              painter: _near
                  ? NextKmSketch(_track, _motion.distance, scale: 0.6 * s)
                  : ProfileSketch(
                      _track,
                      _motion.distance,
                      _ride?.ghost,
                      scale: 0.6 * s,
                    ),
            ),
          ),
        ),
      ),
    ),
  );

  /// The rider's own numbers, and the way to pause. On its side the slope
  /// is not among them but over the profile, as on the TV.
  Widget _numbers(double s, bool wide) => HudNumbers(
    trainer: trainer,
    heartRate: widget.heartRate,
    ftp: _ftp,
    maxHeartRate: _maxHeartRate,
    scale: s,
    onTheEdge: wide,
    more: wide ? const [] : [_slopeFigure(s)],
  );

  /// How steep the road is, and how far off the next bend.
  Widget _slopeFigure(double s) => ValueListenableBuilder(
    valueListenable: _figuresChanged,
    builder: (context, _, _) {
      final slope = trainer.slope.value;
      final distance = _ride?.distance ?? 0;
      final bend = _track.bends.where((b) => b > distance).firstOrNull;
      return HudFigure(
        slope.toStringAsFixed(1),
        bend != null && bend - distance < 300
            ? 'bend in ${((bend - distance) / 10).round() * 10} m'
            : 'slope',
        unit: '%',
        size: 34 * s,
        color: gradeColor(slope),
      );
    },
  );
}
