import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trainer/trainer_controller.dart';
import 'workout.dart';

/// Leads the rider through a workout, telling the trainer what to hold.
///
/// Its clock only runs while the rider pedals. Notifies once a second while it
/// does, and on every change.
class WorkoutRunner extends ChangeNotifier {
  WorkoutRunner(
    this.workout,
    this._trainer, {
    required this.ftp,
    this._heartRate,
    this.maxHeartRate,
  });

  /// Above this share of the maximum, the heart rate is too high.
  static const heartLimit = 0.95;

  /// How long it has to stay there before the target drops, and again.
  static const _firstEase = 15;
  static const _nextEase = 30;

  /// Cadence below this, for this long, means the rider cannot hold the ramp.
  static const _givingUpRpm = 50;
  static const _givingUpAfter = 8;

  final Workout workout;
  final TrainerController _trainer;
  final ValueListenable<int?>? _heartRate;
  final int? maxHeartRate;

  /// Unused by the fitness test, which is in watts.
  final int ftp;

  Timer? _timer;
  int _index = 0;
  int _inStep = 0;
  bool _done = false;

  /// The rider's easier or harder, in twentieths: 20 is as planned.
  int _effort = 20;

  /// Lowered while the heart rate is too high; never raised again by itself.
  int _heartEase = 20;
  int _heartHigh = 0;
  int _struggling = 0;
  final _rampPower = <int>[];

  int get index => _index;
  bool get done => _done;
  WorkoutStep get step => workout.steps[_index];
  WorkoutStep? get next =>
      _index + 1 < workout.steps.length ? workout.steps[_index + 1] : null;
  Duration get stepLeft => step.duration - Duration(seconds: _inStep);
  Duration get left => workout.steps
      .skip(_index + 1)
      .fold(stepLeft, (total, step) => total + step.duration);

  /// 100 is as planned.
  int get effortPercent => _effort * 5;
  bool get easedForHeart => _heartEase < 20;

  int get targetWatts =>
      (step.targetFor(ftp) * (_effort / 20) * (_heartEase / 20)).round();

  /// From the fitness test: three quarters of the best minute on the ramp, or
  /// null when the ramp was shorter than that.
  int? get measuredFtp {
    if (!workout.isTest || _rampPower.length < 60) return null;
    var sum = 0;
    var best = 0;
    for (var i = 0; i < _rampPower.length; i++) {
      sum += _rampPower[i];
      if (i >= 60) sum -= _rampPower[i - 60];
      if (i >= 59 && sum > best) best = sum;
    }
    return (best / 60 * 0.75).round();
  }

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => tick());
    _apply();
  }

  /// One second of the workout, if the rider is riding it.
  @visibleForTesting
  void tick() {
    if (_done ||
        _trainer.paused.value ||
        _trainer.link.value != LinkState.connected) {
      return;
    }
    final onRamp = workout.isTest && _index > 0;
    final pedaling = (_trainer.speed.value ?? 0) > 0;
    if (onRamp) {
      final rpm = _trainer.cadence.value ?? 0;
      _struggling = !pedaling || rpm < _givingUpRpm ? _struggling + 1 : 0;
      if (_struggling >= _givingUpAfter) return finish();
    }
    if (!pedaling) return;
    if (onRamp) _rampPower.add(_trainer.power.value ?? 0);
    _watchHeart();
    _inStep++;
    if (_inStep >= step.duration.inSeconds) return _advance();
    _apply();
    notifyListeners();
  }

  /// Jumps to the next step. The test cannot be skipped through.
  void skip() {
    if (_done || workout.isTest) return;
    _advance();
  }

  /// Five percent harder, or easier for a negative [by].
  void adjust(int by) {
    if (_done || workout.isTest) return;
    _effort = (_effort + by).clamp(14, 26);
    _apply();
    notifyListeners();
  }

  /// Ends the workout and gives the rider a flat road again.
  void finish() {
    if (_done) return;
    _done = true;
    _timer?.cancel();
    _trainer.setSlope(0);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _advance() {
    if (next == null) return finish();
    _index++;
    _inStep = 0;
    _apply();
    notifyListeners();
  }

  void _apply() {
    if (!_done) _trainer.setTargetPower(targetWatts);
  }

  /// A test is meant to take the heart to its limit, so it is left alone.
  void _watchHeart() {
    final bpm = _heartRate?.value;
    final max = maxHeartRate;
    if (workout.isTest || bpm == null || max == null) return;
    if (bpm <= max * heartLimit) {
      _heartHigh = 0;
      return;
    }
    _heartHigh++;
    if (_heartHigh < _firstEase || _heartEase <= 14) return;
    _heartEase--;
    _heartHigh = _firstEase - _nextEase;
  }
}
