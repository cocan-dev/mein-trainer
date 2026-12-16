import 'dart:async';

import 'package:flutter/foundation.dart';

/// Power averaged over the last three seconds, so that what shows the effort
/// zone does not flicker.
class AveragePower extends ValueNotifier<int?> {
  AveragePower(this._power) : super(null) {
    _timer = Timer.periodic(step, (_) => tick());
  }

  static const step = Duration(milliseconds: 250);
  static const _length = 12;

  final ValueListenable<int?> _power;
  late final Timer _timer;
  final _samples = <int>[];

  @visibleForTesting
  void tick() {
    final watts = _power.value;
    if (watts == null) {
      _samples.clear();
    } else {
      _samples.add(watts);
      if (_samples.length > _length) _samples.removeAt(0);
    }
    value = _samples.isEmpty
        ? null
        : (_samples.reduce((a, b) => a + b) / _samples.length).round();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
