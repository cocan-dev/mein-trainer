/// Tacx FE-C over Bluetooth: ANT+ fitness equipment messages carried over a
/// Tacx serial service. Trainers such as the Neo use it instead of FTMS.
library;

import 'dart:typed_data';

import '../trainer/trainer_protocol.dart';

const fecService = '6e40fec1-b5a3-f393-e0a9-e50e24dcca9e';

/// Trainer to phone.
const fecNotifyChar = '6e40fec2-b5a3-f393-e0a9-e50e24dcca9e';

/// Phone to trainer.
const fecWriteChar = '6e40fec3-b5a3-f393-e0a9-e50e24dcca9e';

const _sync = 0xa4;
const _payloadLength = 9; // channel + 8 byte page
const _messageLength = _payloadLength + 4;
const _broadcast = 0x4e;
const _acknowledged = 0x4f;
const _channel = 0x05;

const generalPage = 0x10;
const trainerPage = 0x19;
const windResistancePage = 0x32;
const trackResistancePage = 0x33;
const userConfigurationPage = 0x37;
const targetPowerPage = 0x31;

int _checksum(Iterable<int> bytes) => bytes.fold(0, (a, b) => a ^ b);

/// Wraps an 8 byte data page into a message for the trainer.
Uint8List fecMessage(List<int> page) {
  final body = [_sync, _payloadLength, _acknowledged, _channel, ...page];
  return Uint8List.fromList([...body, _checksum(body)]);
}

/// Data page 50: tells the trainer the wind, in whole km/h counted from -127.
/// The wind drag and the drafting are marked as not given, so the trainer keeps
/// its own.
Uint8List windResistance({required double headwindKmh}) => fecMessage([
  windResistancePage,
  0xff, 0xff, 0xff, 0xff, 0xff, //
  headwindKmh.round().clamp(-127, 127) + 127,
  0xff,
]);

/// Data page 51: tells the trainer which road to feel like.
Uint8List trackResistance({
  required double gradePercent,
  double rollingResistance = 0.004,
}) {
  // Grade is sent in steps of 0.01 %, counted from -200 %.
  final grade = ((gradePercent + 200) * 100).round();
  return fecMessage([
    trackResistancePage,
    0xff, 0xff, 0xff, 0xff, //
    grade & 0xff, grade >> 8,
    (rollingResistance / 0.00005).round(),
  ]);
}

/// Data page 49: tells the trainer what power to hold, in quarter watts.
Uint8List targetPower(int watts) {
  final quarters = watts * 4;
  return fecMessage([
    targetPowerPage,
    0xff, 0xff, 0xff, 0xff, 0xff, //
    quarters & 0xff, quarters >> 8,
  ]);
}

/// Data page 55: tells the trainer the rider's weight, in steps of 10 g. The
/// bike's weight, the wheel and the gear are marked as not given, so the
/// trainer keeps its own.
Uint8List userConfiguration({required double riderKg}) {
  final weight = (riderKg * 100).round();
  return fecMessage([
    userConfigurationPage,
    weight & 0xff, weight >> 8, 0xff, //
    0xff, 0xff, 0xff, 0x00,
  ]);
}

/// Cuts the notifications into data pages. A message normally arrives whole,
/// but a split or damaged one must not derail the ones after it.
class FecReader {
  final _buffer = <int>[];

  List<Uint8List> add(Uint8List bytes) {
    _buffer.addAll(bytes);
    final pages = <Uint8List>[];
    while (_buffer.isNotEmpty) {
      if (_buffer[0] != _sync ||
          (_buffer.length > 1 && _buffer[1] != _payloadLength)) {
        _buffer.removeAt(0);
        continue;
      }
      if (_buffer.length < _messageLength) break;
      final type = _buffer[2];
      if (_checksum(_buffer.take(_messageLength)) != 0 ||
          (type != _broadcast && type != _acknowledged)) {
        _buffer.removeAt(0);
        continue;
      }
      pages.add(Uint8List.fromList(_buffer.sublist(4, 12)));
      _buffer.removeRange(0, _messageLength);
    }
    return pages;
  }
}

/// The live values on a data page, or null for pages without any.
BikeData? parseFecPage(Uint8List page) {
  switch (page[0]) {
    case generalPage:
      // Speed in mm/s.
      final speed = page[4] | page[5] << 8;
      return speed == 0xffff ? null : BikeData(speedKmh: speed * 0.0036);
    case trainerPage:
      final cadence = page[2];
      final power = page[5] | (page[6] & 0x0f) << 8;
      return BikeData(
        cadenceRpm: cadence == 0xff ? null : cadence.toDouble(),
        powerW: power == 0xfff ? null : power,
      );
    default:
      return null;
  }
}
