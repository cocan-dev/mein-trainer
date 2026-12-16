import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trainer/trainer_controller.dart';
import 'ride.dart';
import 'ride_store.dart';

/// Writes down the ride once per second, from when the rider first pedals.
///
/// While the trainer is out of reach nothing is written, and the recording
/// carries on after reconnecting.
class RideRecorder {
  RideRecorder(this._trainer, this._store, {this._heartRate, this._label});

  /// What is being ridden, kept with the recording.
  final RideLabel? _label;

  final TrainerController _trainer;
  final RideStore _store;
  final ValueListenable<int?>? _heartRate;

  final recording = ValueNotifier(false);

  /// Whether anything has been written down: a ride worth asking about.
  bool get hasRide => _id != null;

  /// The ride as recorded up to now, or null before the first pedal stroke.
  Ride? get soFar {
    final id = _id;
    return id == null ? null : Ride(id, _samples, saved: false, label: _label);
  }

  /// Set when samples cannot be written.
  final problem = ValueNotifier<String?>(null);

  Timer? _timer;
  String? _id;
  final _samples = <RideSample>[];
  Future<void> _writes = Future.value();
  bool _wasPaused = false;

  /// Begins a new recording, with distance and time from zero.
  void start() {
    if (recording.value) return;
    _trainer.resetTotals();
    _id = null;
    _samples.clear();
    _wasPaused = false;
    problem.value = null;
    recording.value = true;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => record());
  }

  /// Takes one sample, if there is anything to take.
  @visibleForTesting
  void record() {
    if (!recording.value) return;
    if (_trainer.paused.value) {
      _wasPaused = _id != null;
      return;
    }
    if (_trainer.link.value != LinkState.connected) return;
    // Blank values mean the trainer has gone quiet.
    if (_trainer.speed.value == null && _trainer.power.value == null) return;

    final sample = RideSample(
      time: _trainer.now().toUtc(),
      powerW: _trainer.power.value,
      cadenceRpm: _trainer.cadence.value,
      speedKmh: _trainer.speed.value,
      distanceM: _trainer.distanceMeters.value,
      slopePercent: _trainer.slope.value,
      afterPause: _wasPaused,
      heartRateBpm: _heartRate?.value,
    );
    if (_id == null && !sample.moving) return;
    // FIT counts whole seconds; an early timer tick must not double one.
    if (_samples.isNotEmpty &&
        sample.time.millisecondsSinceEpoch ~/ 1000 ==
            _samples.last.time.millisecondsSinceEpoch ~/ 1000) {
      return;
    }
    _wasPaused = false;
    final first = _id == null;
    final id = _id ??= '${sample.time.millisecondsSinceEpoch}';
    _samples.add(sample);
    final label = _label;
    if (first && label != null) {
      _writes = _writes
          .then((_) => _store.label(id, label))
          // Only the name is lost; the samples say whether saving works.
          .catchError((Object error) => debugPrint('Naming failed: $error'));
    }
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

  /// Stops recording. Returns the ride, still to be saved or discarded, or null
  /// when nobody pedaled.
  Future<Ride?> stop() async {
    if (!recording.value) return null;
    _timer?.cancel();
    recording.value = false;
    _trainer.paused.value = false;
    await _writes;
    final id = _id;
    if (id == null) return null;
    return Ride(id, _samples, saved: false, label: _label);
  }

  void dispose() => _timer?.cancel();
}
