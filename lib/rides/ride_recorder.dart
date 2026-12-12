import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trainer/trainer_controller.dart';
import 'ride.dart';
import 'ride_store.dart';

/// Writes down the current ride once per second.
///
/// Recording starts with the first pedal stroke. While the trainer is out of
/// reach nothing is written, and the ride carries on after reconnecting.
class RideRecorder {
  RideRecorder(this._trainer, this._store, {this._now = DateTime.now});

  final TrainerController _trainer;
  final RideStore _store;
  final DateTime Function() _now;

  /// Set when samples cannot be written.
  final problem = ValueNotifier<String?>(null);

  Timer? _timer;
  String? _id;
  final _samples = <RideSample>[];
  Future<void> _writes = Future.value();
  bool _wasPaused = false;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => record());
  }

  /// Takes one sample, if there is anything to take.
  @visibleForTesting
  void record() {
    if (_trainer.paused.value) {
      _wasPaused = _id != null;
      return;
    }
    if (_trainer.link.value != LinkState.connected) return;
    // Blank values mean the trainer has gone quiet.
    if (_trainer.speed.value == null && _trainer.power.value == null) return;

    final sample = RideSample(
      time: _now().toUtc(),
      powerW: _trainer.power.value,
      cadenceRpm: _trainer.cadence.value,
      speedKmh: _trainer.speed.value,
      distanceM: _trainer.distanceMeters.value,
      slopePercent: _trainer.slope.value,
      afterPause: _wasPaused,
    );
    if (_id == null && !sample.moving) return;
    // FIT counts whole seconds; an early timer tick must not double one.
    if (_samples.isNotEmpty &&
        sample.time.millisecondsSinceEpoch ~/ 1000 ==
            _samples.last.time.millisecondsSinceEpoch ~/ 1000) {
      return;
    }
    _wasPaused = false;
    final id = _id ??= '${sample.time.millisecondsSinceEpoch}';
    _samples.add(sample);
    _writes = _writes
        .then((_) => _store.append(id, sample))
        .then(
          (_) => problem.value = null,
          onError: (Object error) {
            debugPrint('Saving the ride failed: $error');
            problem.value = 'The ride cannot be saved. Is the phone full?';
          },
        );
  }

  /// Stops recording. Returns the ride, or null when nobody pedaled.
  Future<Ride?> finish() async {
    _timer?.cancel();
    _timer = null;
    await _writes;
    final id = _id;
    if (id == null) return null;
    return Ride(id, _samples);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
