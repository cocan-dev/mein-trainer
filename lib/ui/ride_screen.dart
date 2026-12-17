import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import '../settings/settings_store.dart';
import '../sound/sound_director.dart';
import '../sound/sound_scope.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_link.dart';
import '../tv/tv_message.dart';
import '../workouts/workout.dart';
import '../workouts/workout_runner.dart';
import 'average_power.dart';
import 'cheer_view.dart';
import 'coach.dart';
import 'end_ride.dart';
import 'format.dart';
import 'ftp_dialog.dart';
import 'link_status.dart';
import 'peeking_goat.dart';
import 'ride_controls.dart';
import 'ride_hud.dart';
import 'riding_pose.dart';
import 'road_scene.dart';
import 'workout_panel.dart';

/// The road ahead with the live numbers and the slope. Closes with the [Ride]
/// the rider saved, if any.
class RideScreen extends StatefulWidget {
  const RideScreen({
    super.key,
    required this.trainer,
    required this.heartRate,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
    this.workout,
  });

  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;

  /// Null to ride freely, setting the slope.
  final Workout? workout;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  TrainerController get trainer => widget.trainer;

  late final _recorder = RideRecorder(
    trainer,
    widget.store,
    heartRate: widget.heartRate.bpm,
    label: switch (widget.workout) {
      final workout? => (kind: RideKind.workout, name: workout.name),
      null => (kind: RideKind.free, name: 'Free ride'),
    },
  );
  late final _averagePower = AveragePower(trainer.power);
  final _ftp = ValueNotifier<int?>(null);
  final _maxHeartRate = ValueNotifier<int?>(null);
  bool _asking = false;
  bool _ending = false;
  WorkoutRunner? _runner;
  bool _resultShown = false;

  /// Where the ride is also shown, if anywhere, and what tells it.
  TvLink? _tv;
  Timer? _tvTimer;

  /// What the rider hears from this phone.
  SoundCenter? _soundCenter;
  SoundDirector? _sound;

  /// The coach, and what he is saying.
  final _coach = Coach();
  final _cheer = ValueNotifier<Cheer?>(null);
  Timer? _coachTimer;

  /// Whether a workout, not the rider, is deciding the resistance.
  bool get _led => widget.workout != null && !(_runner?.done ?? false);

  @override
  void initState() {
    super.initState();
    widget.keepAwake(true);
    _loadRider();
    _coachTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _cheer.value = _coach.follow(
        RideState(
          running: !trainer.paused.value && !_ending,
          pedaling: isPedaling(
            watts: trainer.power.value ?? 0,
            rpm: trainer.cadence.value,
          ),
          kmh: trainer.speed.value ?? 0,
          grade: trainer.slope.value,
        ),
        0.25,
      );
      _hear(0.25);
    });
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
  }

  /// Makes the sound of the ride, if this phone is the one to make it: the
  /// TV does when it is connected, unless the rider wants it here.
  void _hear(double dt) {
    final sound = _sound, center = _soundCenter;
    if (sound == null || center == null) return;
    final connected = _tv?.status.value == TvStatus.connected;
    if (!center.settings.value.phonePlays(tvConnected: connected)) {
      sound.hush();
      return;
    }
    final paused = trainer.paused.value;
    sound.update(
      SoundScene(
        kmh: paused ? 0 : trainer.speed.value ?? 0,
        grade: trainer.slope.value,
        riding: !paused && !_ending,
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
      TvRideStart(
        name: widget.workout?.name ?? 'Free ride',
        steps: _runner?.workout.steps ?? const [],
        sound: _soundCenter?.settings.value.toText(),
      ),
    );
    void tell() => tv.update(
      TvRideNow(
        distance: trainer.distanceMeters.value,
        seconds: trainer.movingTime.value.inSeconds.toDouble(),
        speed: trainer.speed.value ?? 0,
        paused: trainer.paused.value,
        slope: trainer.slope.value,
        recording: _recorder.recording.value,
        watts: trainer.power.value,
        heart: widget.heartRate.bpm.value,
        cadence: trainer.cadence.value,
        ftp: _ftp.value,
        maxHeartRate: _maxHeartRate.value,
        trouble: trainer.reconnecting.value
            ? 'Trainer lost. Start pedaling.'
            : trainer.problem.value ?? _recorder.problem.value,
        cheer: _cheer.value,
        workout: _workoutForTv(),
      ),
    );
    tell();
    _tvTimer = Timer.periodic(const Duration(milliseconds: 250), (_) => tell());
  }

  TvWorkout? _workoutForTv() {
    final runner = _runner;
    if (runner == null) return null;
    if (runner.done) {
      final ftp = runner.workout.isTest ? runner.measuredFtp : null;
      return (
        title: runner.workout.isTest ? 'Test finished' : 'Workout complete',
        left: null,
        below: ftp == null
            ? 'Ride on, or end the ride on your phone.'
            : 'Your FTP is about $ftp W.',
        done: 1,
        target: null,
        warning: null,
      );
    }
    return (
      title: stepName(runner.workout, runner.index),
      left: formatDuration(runner.stepLeft),
      below: belowStep(runner),
      done: 1 - runner.left.inSeconds / runner.workout.duration.inSeconds,
      target: runner.targetWatts,
      warning: runner.easedForHeart
          ? 'Heart rate too high: the target is lowered.'
          : null,
    );
  }

  @override
  void dispose() {
    _tvTimer?.cancel();
    _coachTimer?.cancel();
    _sound?.hush();
    _cheer.dispose();
    _tv?.endRide();
    _runner?.dispose();
    _recorder.dispose();
    _averagePower.dispose();
    _ftp.dispose();
    _maxHeartRate.dispose();
    widget.keepAwake(false);
    super.dispose();
  }

  /// The numbers the zones and the workout targets come from.
  Future<void> _loadRider() async {
    try {
      final watts = await widget.settings.readFtp();
      final profile = await widget.settings.readProfile();
      if (!mounted) return;
      _ftp.value = watts;
      _maxHeartRate.value = profile.zoneMaxHeartRate;
    } catch (error) {
      debugPrint('Reading the rider settings failed: $error');
    }
    if (!mounted) return;
    // The ride records itself; it begins when the rider first pedals.
    _recorder.start();
    _startWorkout();
    _tellTv();
  }

  void _startWorkout() {
    final workout = widget.workout;
    final ftp = _ftp.value;
    // Without an FTP there are no targets; only the test does not need one.
    if (workout == null || (ftp == null && !workout.isTest)) return;
    final runner = WorkoutRunner(
      workout,
      trainer,
      ftp: ftp ?? 0,
      heartRate: widget.heartRate.bpm,
      maxHeartRate: _maxHeartRate.value,
    )..addListener(_onWorkout);
    setState(() => _runner = runner);
    runner.start();
  }

  void _onWorkout() {
    final runner = _runner!;
    if (!runner.done || _resultShown) return;
    _resultShown = true;
    // The slope controls come back.
    setState(() {});
    if (runner.workout.isTest && !_ending) _offerResult(runner.measuredFtp);
  }

  Future<void> _offerResult(int? watts) async {
    final old = _ftp.value;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Test finished'),
        content: Text(
          watts == null
              ? 'The ramp was too short to measure your FTP.'
              : 'Your FTP is about $watts W.'
                    '${old == null ? '' : ' Before, it was $old W.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(watts == null ? 'Close' : 'Not now'),
          ),
          if (watts != null)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text('Save $watts W'),
            ),
        ],
      ),
    );
    if (save != true || !mounted) return;
    _ftp.value = watts;
    try {
      await widget.settings.writeFtp(watts);
    } catch (error) {
      debugPrint('Saving the FTP failed: $error');
    }
  }

  Future<void> _setFtp() async {
    final watts = await showDialog<int>(
      context: context,
      builder: (_) => FtpDialog(current: _ftp.value),
    );
    if (watts == null || !mounted) return;
    _ftp.value = watts;
    try {
      await widget.settings.writeFtp(watts);
    } catch (error) {
      debugPrint('Saving the FTP failed: $error');
    }
  }

  Future<void> _confirmEnd() async {
    if (_asking || _ending) return;
    _asking = true;
    final end = await endRide(
      context,
      recorder: _recorder,
      store: widget.store,
      note: _led && widget.workout!.isTest
          ? 'For a test result, press “I’m done” instead.'
          : null,
    );
    _asking = false;
    if (end == null) return;
    _ending = true;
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
        body: LayoutBuilder(
          builder: (context, screen) {
            final size = screen.biggest;
            final wide = size.width > size.height;
            final s = hudScale(size);
            return Stack(
              fit: StackFit.expand,
              children: [
                _DragToSlope(
                  trainer: trainer,
                  enabled: !_led,
                  child: RoadScene(
                    slope: trainer.slope,
                    speed: trainer.speed,
                    horizonAt: wide ? 0.5 : 0.47,
                  ),
                ),
                const HudShade(),
                // Under the numbers, so he never hides one.
                ListenableBuilder(
                  listenable: Listenable.merge([trainer.paused, _ftp]),
                  builder: (context, _) => trainer.paused.value
                      ? const SizedBox.shrink()
                      : PeekingGoat(power: trainer.power, ftp: _ftp.value),
                ),
                ValueListenableBuilder(
                  valueListenable: trainer.paused,
                  builder: (context, paused, _) => paused
                      ? PausedLayer(trainer: trainer, onEnd: _confirmEnd)
                      : HudLayout(
                          lead: _lead(s),
                          corner: HudKey(
                            label: 'End ride',
                            icon: Icons.close,
                            size: 46 * s,
                            onPressed: _confirmEnd,
                          ),
                          numbers: _numbers(s, wide),
                          foot: _foot(s),
                          cheer: ValueListenableBuilder(
                            valueListenable: _cheer,
                            builder: (context, cheer, _) =>
                                CheerSpot(cheer: cheer, scale: s),
                          ),
                        ),
                ),
                SafeArea(
                  child: Align(
                    alignment: wide
                        ? Alignment.topCenter
                        : const Alignment(0, -0.2),
                    child: LinkStatus(trainer: trainer, recorder: _recorder),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// What the ride is: the step of a workout, or how far it has come.
  Widget _lead(double s) {
    final runner = _runner;
    final recorded = IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          _recorder.recording,
          trainer.movingTime,
          trainer.distanceMeters,
        ]),
        builder: (context, _) {
          final time = formatDuration(trainer.movingTime.value);
          final km = formatKm(trainer.distanceMeters.value);
          return Row(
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
                _led
                    ? '$time  ·  $km km'
                    : _recorder.hasRide
                    ? '$km km'
                    : widget.workout?.name ?? 'Slope ride',
                style: hudStyle(
                  15 * s,
                  color: hudQuiet,
                  weight: FontWeight.w600,
                ),
              ),
            ],
          );
        },
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (runner != null) ...[
          WorkoutPanel(runner, scale: s),
          SizedBox(height: 12 * s),
        ],
        if (!_led)
          IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: trainer.movingTime,
              builder: (context, time, _) => Text(
                formatDuration(time),
                style: hudStyle(64 * s).copyWith(letterSpacing: -s),
              ),
            ),
          ),
        recorded,
        ValueListenableBuilder(
          valueListenable: _ftp,
          builder: (context, ftp, _) => ftp != null || _led
              ? const SizedBox.shrink()
              : Padding(
                  padding: EdgeInsets.only(top: 8 * s),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x26ffffff),
                      side: const BorderSide(color: Color(0x44ffffff)),
                    ),
                    onPressed: _setFtp,
                    child: const Text('Set your FTP for effort colors'),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _numbers(double s, bool wide) {
    final runner = _runner;
    final bend = _led && runner != null && !runner.workout.isTest;
    return ListenableBuilder(
      listenable: Listenable.merge([_ftp, _maxHeartRate, trainer.targetPower]),
      builder: (context, _) {
        final ftp = _ftp.value;
        // A workout under way keeps the FTP it started with.
        final change = ftp != null && !_led;
        return HudNumbers(
          trainer: trainer,
          heartRate: widget.heartRate,
          averagePower: _averagePower,
          ftp: ftp,
          maxHeartRate: _maxHeartRate.value,
          target: trainer.targetPower.value,
          onPower: change ? _setFtp : null,
          powerLabel: change ? 'Change FTP, now $ftp watts' : null,
          exactSpeed: true,
          scale: s,
          onTheEdge: wide,
          // Five percent at a time. The fitness test cannot be bent.
          keys: [
            if (bend) ...[
              HudKey(
                label: 'Harder',
                icon: Icons.add,
                size: 56 * s,
                caption: 'Harder',
                onPressed: () => runner.adjust(1),
              ),
              HudKey(
                label: 'Easier',
                icon: Icons.remove,
                size: 56 * s,
                caption: 'Easier',
                onPressed: () => runner.adjust(-1),
              ),
            ],
          ],
        );
      },
    );
  }

  /// How steep the road is, between the two buttons that change it. A workout
  /// decides the resistance itself.
  Widget _foot(double s) {
    if (_led) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([trainer.slope, trainer.link]),
      builder: (context, _) {
        final ready = trainer.link.value == LinkState.connected;
        final slope = trainer.slope.value;
        Widget key(String label, IconData icon, double? by) => HudKey(
          label: label,
          icon: icon,
          size: 62 * s,
          caption: label,
          repeats: true,
          onPressed: ready && by != null ? () => trainer.changeSlope(by) : null,
        );
        return Row(
          children: [
            key(
              'Flatter',
              Icons.remove,
              slope > TrainerController.minSlope
                  ? -TrainerController.slopeStep
                  : null,
            ),
            Expanded(
              child: SizedBox(
                height: 62 * s,
                child: SlopeReadout(trainer: trainer),
              ),
            ),
            key(
              'Steeper',
              Icons.add,
              slope < TrainerController.maxSlope
                  ? TrainerController.slopeStep
                  : null,
            ),
          ],
        );
      },
    );
  }
}

/// Dragging the scenery up makes the road steeper, down flatter.
class _DragToSlope extends StatefulWidget {
  const _DragToSlope({
    required this.trainer,
    required this.enabled,
    required this.child,
  });

  final TrainerController trainer;

  /// Not while a workout holds the power.
  final bool enabled;
  final Widget child;

  @override
  State<_DragToSlope> createState() => _DragToSlopeState();
}

class _DragToSlopeState extends State<_DragToSlope> {
  /// A finger's travel for one percent.
  static const _perPercent = 16.0;

  double _from = 0;
  double _travel = 0;

  @override
  Widget build(BuildContext context) {
    final trainer = widget.trainer;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onVerticalDragStart: (_) {
        _from = trainer.slope.value;
        _travel = 0;
      },
      onVerticalDragUpdate: (drag) {
        if (!widget.enabled || trainer.link.value != LinkState.connected) {
          return;
        }
        _travel -= drag.delta.dy;
        trainer.setSlope(_from + _travel / _perPercent);
      },
      child: widget.child,
    );
  }
}
