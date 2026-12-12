import 'dart:typed_data';

import '../trainer/trainer_protocol.dart';
import 'fec.dart';

/// Trainers that speak Tacx FE-C over Bluetooth. There is no asking for control
/// and no answer to a command: a delivered write is all the confirmation.
class FecProtocol extends TrainerProtocol {
  FecProtocol({
    required super.ble,
    required super.deviceId,
    required super.onData,
  });

  final _reader = FecReader();

  @override
  Future<void> open() async {
    step = 'listening for live data';
    await listen(fecService, fecNotifyChar, (bytes) {
      for (final page in _reader.add(bytes)) {
        final data = parseFecPage(page);
        if (data != null) onData(data);
      }
    });
  }

  @override
  Future<void> setSlope(double percent) =>
      _send(trackResistance(gradePercent: percent));

  @override
  Future<void> setTargetPower(int watts) => _send(targetPower(watts));

  @override
  Future<void> setRiderWeight(double kg) =>
      _send(userConfiguration(riderKg: kg));

  Future<void> _send(Uint8List message) =>
      ble.write(deviceId, fecService, fecWriteChar, message);
}
