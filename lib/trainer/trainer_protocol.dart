import 'dart:async';
import 'dart:typed_data';

import '../ble/ble_transport.dart';

/// One notification's worth of live values. A field is null when the trainer
/// did not include it; trainers spread their values over several messages.
class BikeData {
  const BikeData({this.speedKmh, this.cadenceRpm, this.powerW});

  final double? speedKmh;
  final double? cadenceRpm;
  final int? powerW;
}

/// How one kind of trainer is talked to.
abstract class TrainerProtocol {
  TrainerProtocol({
    required this.ble,
    required this.deviceId,
    required this.onData,
  });

  final BleTransport ble;
  final String deviceId;
  final void Function(BikeData) onData;

  /// What [open] is doing, for the error message when it fails.
  String step = 'setting up';

  final _subscriptions = <StreamSubscription<Uint8List>>[];

  /// Starts the live values and gets ready to take a slope.
  Future<void> open();

  /// [headwindKmh] is the wind met head on; less than nothing pushes from
  /// behind. Throws if the trainer does not take the slope.
  Future<void> setSlope(double percent, {double headwindKmh = 0});

  /// Makes the trainer hold this power whatever the speed, until a slope is
  /// set again. Throws if the trainer does not take it.
  Future<void> setTargetPower(int watts);

  /// Does nothing for trainers that cannot be told; FTMS has no such command.
  Future<void> setRiderWeight(double kg) async {}

  Future<void> listen(
    String service,
    String characteristic,
    void Function(Uint8List) onValue, {
    bool indications = false,
  }) async {
    final values = await ble.subscribe(
      deviceId,
      service,
      characteristic,
      indications: indications,
    );
    _subscriptions.add(values.listen(onValue));
  }

  void close() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
  }
}
