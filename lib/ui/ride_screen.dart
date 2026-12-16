import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_link.dart';
import '../tv/tv_message.dart';
import '../workouts/workout.dart';
import '../workouts/workout_runner.dart';
import 'average_power.dart';
import 'end_ride.dart';
import 'format.dart';
import 'ftp_dialog.dart';
import 'link_status.dart';
import 'live_text.dart';
import 'power_gauge.dart';
import 'ride_controls.dart';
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
  late final _averagePower = AveragePower(trainer);
  final _ftp = ValueNotifier<int?>(null);
  final _maxHeartRate = ValueNotifier<int?>(null);
  bool _asking = false;
  bool _ending = false;
  WorkoutRunner? _runner;
  bool _resultShown = false;

  /// Where the ride is also shown, if anywhere, and what tells it.
  TvLink? _tv;
  Timer? _tvTimer;

  /// Whether a workout, not the rider, is deciding the resistance.
  bool get _led => widget.workout != null && !(_runner?.done ?? false);

  @override
  void initState() {
    super.initState();
    widget.keepAwake(true);
    _loadRider();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tv = TvScope.of(context);
  }

  /// Keeps the TV told about the ride. Without a TV this goes nowhere.
  void _tellTv() {
    final tv = _tv;
    if (tv == null) return;
    tv.startRide(
      TvRideStart(
        name: widget.workout?.name ?? 'Free ride',
        steps: _runner?.workout.steps ?? const [],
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
        // The scenery reaches to the top; the content starts below the bar.
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          scrolledUnderElevation: 0,
          centerTitle: true,
          // Shrinks rather than overflows with large system fonts.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: _Title(
              trainer: trainer,
              recorder: _recorder,
              name: widget.workout?.name ?? 'Slope ride',
            ),
          ),
          leading: IconButton(
            tooltip: 'End ride',
            icon: const Icon(Icons.close),
            onPressed: _confirmEnd,
          ),
          actions: [
            ValueListenableBuilder(
              valueListenable: trainer.link,
              builder: (_, link, _) => Padding(
                padding: const EdgeInsets.only(right: 16),
                child: link == LinkState.connected
                    ? Icon(
                        Icons.bluetooth_connected,
                        color: Theme.of(context).colorScheme.primary,
                        semanticLabel: 'Connected',
                      )
                    : const Icon(
                        Icons.bluetooth_disabled,
                        semanticLabel: 'Not connected',
                      ),
              ),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, screen) {
            final wide = screen.maxWidth > screen.maxHeight;
            return Stack(
              fit: StackFit.expand,
              children: [
                _DragToSlope(
                  trainer: trainer,
                  enabled: !_led,
                  child: RoadScene(
                    slope: trainer.slope,
                    speed: trainer.speed,
                    roadCenter: wide ? 0.74 : 0.5,
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      LinkStatus(trainer: trainer, recorder: _recorder),
                      Expanded(
                        child: ValueListenableBuilder(
                          valueListenable: trainer.paused,
                          builder: (context, paused, _) =>
                              wide ? _sideways(paused) : _upright(paused),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget get _gauge => PowerGauge(
    power: trainer.power,
    averagePower: _averagePower,
    ftp: _ftp,
    // A workout under way keeps the FTP it started with.
    onSetFtp: _led ? null : _setFtp,
    target: trainer.targetPower,
    heartRate: widget.heartRate,
    maxHeartRate: _maxHeartRate,
  );

  Widget get _offerFtp => ValueListenableBuilder(
    valueListenable: _ftp,
    builder: (context, ftp, _) => ftp != null || _led
        ? const SizedBox.shrink()
        : TextButton(
            onPressed: _setFtp,
            child: const Text('Set your FTP for effort colors'),
          ),
  );

  /// The workout panel, shrunk if need be, or else only the road.
  Widget get _middle {
    final runner = _runner;
    if (runner == null) return const SizedBox.expand();
    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: box.maxWidth,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: WorkoutPanel(runner),
          ),
        ),
      ),
    );
  }

  /// Fades what is behind the word Paused, while it is shown.
  Widget _withPause(bool paused, Widget child) => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        ignoring: paused,
        child: Opacity(opacity: paused ? 0.15 : 1, child: child),
      ),
      if (paused) PausedSign(trainer: trainer),
    ],
  );

  Widget get _controls =>
      RideControls(trainer: trainer, onEnd: _confirmEnd, runner: _runner);

  Widget _upright(bool paused) => LayoutBuilder(
    builder: (context, box) => Column(
      children: [
        Expanded(
          child: _withPause(
            paused,
            Column(
              children: [
                SizedBox(
                  width: box.maxWidth - 24,
                  height: min(
                    (box.maxWidth - 24) / PowerGauge.size.aspectRatio,
                    box.maxHeight *
                        (_led
                            ? 0.42
                            // A short screen needs the room for the buttons.
                            : box.maxHeight < 700
                            ? 0.35
                            : 0.46),
                  ),
                  child: _gauge,
                ),
                _offerFtp,
                _Numbers(trainer: trainer),
                Expanded(child: _middle),
              ],
            ),
          ),
        ),
        _controls,
      ],
    ),
  );

  Widget _sideways(bool paused) => Row(
    children: [
      Expanded(
        child: _withPause(
          paused,
          Column(
            children: [
              Expanded(child: SizedBox.expand(child: _gauge)),
              _offerFtp,
              _Numbers(trainer: trainer),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      Expanded(
        child: Column(
          children: [
            Expanded(child: _middle),
            _controls,
          ],
        ),
      ),
    ],
  );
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

/// What is going on, and for how long.
class _Title extends StatelessWidget {
  const _Title({
    required this.trainer,
    required this.recorder,
    required this.name,
  });

  /// Shown until the ride begins.
  final String name;

  final TrainerController trainer;
  final RideRecorder recorder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        recorder.recording,
        trainer.paused,
        trainer.movingTime,
      ]),
      builder: (context, _) {
        if (!recorder.hasRide) return Text(name);
        final time = formatDuration(trainer.movingTime.value);
        // The middle of the screen says it, in large letters.
        if (trainer.paused.value) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(
              Icons.fiber_manual_record,
              size: 16,
              color: Theme.of(context).colorScheme.error,
            ),
            Text(
              'Recording $time',
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xff080b26).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(32),
      ),
      child: Row(
        children: [
          Expanded(
            child: _Metric<int?>(
              'Cadence',
              'rpm',
              trainer.cadence,
              (v) => v?.toString() ?? '–',
            ),
          ),
          Expanded(
            child: _Metric<double?>(
              'Speed',
              'km/h',
              trainer.speed,
              (v) => v == null ? '–' : v.toStringAsFixed(1),
            ),
          ),
          Expanded(
            child: _Metric<double>(
              'Distance',
              'km',
              trainer.distanceMeters,
              formatKm,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric<T> extends StatelessWidget {
  const _Metric(this.name, this.unit, this.value, this.format);

  final String name;
  final String unit;
  final ValueListenable<T> value;
  final String Function(T) format;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: name,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RepaintBoundary(
              child: LiveText<T>(
                value,
                format,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          Text(
            unit,
            style: const TextStyle(color: Color(0xffc9c6e8), fontSize: 17),
          ),
        ],
      ),
    );
  }
}
