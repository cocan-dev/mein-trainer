import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trainer/trainer_controller.dart';

/// The last little while of a ride, for what the screen draws from it.
/// Notifies when the road has moved on.
class RideTrace extends ChangeNotifier {
  RideTrace(this._trainer) {
    _timer = Timer.periodic(step, (_) => tick());
  }

  static const step = Duration(milliseconds: 250);

  /// Half a minute of road.
  static const length = 120;

  /// Power is averaged over three seconds, so the colors do not flicker.
  static const _powerSamples = 12;

  final TrainerController _trainer;
  late final Timer _timer;
  final _power = <int>[];

  /// Slopes ridden, oldest first. Starts as a flat road.
  final road = List<double>.filled(length, 0, growable: true);

  final averagePower = ValueNotifier<int?>(null);

  @visibleForTesting
  void tick() {
    final watts = _trainer.power.value;
    if (watts == null) {
      _power.clear();
    } else {
      _power.add(watts);
      if (_power.length > _powerSamples) _power.removeAt(0);
    }
    averagePower.value = _power.isEmpty
        ? null
        : (_power.reduce((a, b) => a + b) / _power.length).round();

    // The road only passes by while the wheel turns.
    final speed = _trainer.speed.value;
    if (speed == null || speed <= 0 || _trainer.paused.value) return;
    road
      ..removeAt(0)
      ..add(_trainer.slope.value);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer.cancel();
    averagePower.dispose();
    super.dispose();
  }
}
