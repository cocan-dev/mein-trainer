/// Writes a ride as a FIT activity file, the format Strava and Garmin accept.
///
/// Only what an indoor ride needs: one lap, one session, one record per second.
library;

import 'dart:typed_data';

import 'ride.dart';

/// FIT counts seconds from 31 December 1989.
const _fitEpochSeconds = 631065600;

/// How a value is stored: FIT base type, size and the "no value" marker.
enum _Type {
  enumeration(0x00, 1, 0xff),
  uint8(0x02, 1, 0xff),
  sint16(0x83, 2, 0x7fff),
  uint16(0x84, 2, 0xffff),
  uint32(0x86, 4, 0xffffffff),
  uint32z(0x8c, 4, 0);

  const _Type(this.code, this.size, this.invalid);

  final int code;
  final int size;
  final int invalid;
}

/// Field number, type and value.
typedef _Field = (int, _Type, int?);

class _Writer {
  final data = BytesBuilder();

  /// Global message number to the local number it was defined as.
  final _defined = <int, int>{};

  /// A message of one kind must always be given the same fields.
  void message(int global, List<_Field> fields) {
    var local = _defined[global];
    if (local == null) {
      local = _defined[global] = _defined.length;
      data.add([0x40 | local, 0, 0, global & 0xff, global >> 8, fields.length]);
      for (final (number, type, _) in fields) {
        data.add([number, type.size, type.code]);
      }
    }
    data.addByte(local);
    for (final (_, type, value) in fields) {
      var rest = value ?? type.invalid;
      for (var i = 0; i < type.size; i++) {
        data.addByte(rest & 0xff);
        rest >>= 8;
      }
    }
  }
}

/// The checksum FIT uses (CRC-16/ARC).
int fitCrc(List<int> bytes) {
  var crc = 0;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xa001 : crc >> 1;
    }
  }
  return crc;
}

int _timestamp(DateTime time) =>
    time.millisecondsSinceEpoch ~/ 1000 - _fitEpochSeconds;

int? _scaled(num? value, num scale) =>
    value == null ? null : (value * scale).round();

Uint8List encodeFit(Ride ride) {
  if (ride.isEmpty) throw ArgumentError('A ride without samples');
  const cycling = 2;
  const indoorCycling = 6;
  const eventTimer = 0, eventSession = 8, eventLap = 9, eventActivity = 26;
  const eventStart = 0, eventStop = 1, eventStopAll = 4;

  final writer = _Writer();
  final start = _timestamp(ride.start);
  final end = _timestamp(ride.end);
  final elapsedMs = ride.elapsed.inMilliseconds;
  final timerMs = ride.movingTime.inMilliseconds;
  final distanceCm = _scaled(ride.distanceM, 100);

  void timerEvent(int at, int type) => writer.message(21, [
    (253, _Type.uint32, at),
    (0, _Type.enumeration, eventTimer),
    (1, _Type.enumeration, type),
  ]);

  // file_id: an activity file from a "development" manufacturer.
  writer.message(0, [
    (0, _Type.enumeration, 4),
    (1, _Type.uint16, 255),
    (2, _Type.uint16, 1),
    (3, _Type.uint32z, 1),
    (4, _Type.uint32, start),
  ]);
  timerEvent(start, eventStart);

  var previous = start;
  for (final sample in ride.samples) {
    final at = _timestamp(sample.time);
    if (sample.afterPause && at > start) {
      timerEvent(previous, eventStopAll);
      timerEvent(at, eventStart);
    }
    previous = at;
    writer.message(20, [
      (253, _Type.uint32, at),
      (5, _Type.uint32, _scaled(sample.distanceM, 100)),
      (6, _Type.uint16, _scaled(sample.speedKmh, 1000 / 3.6)),
      (7, _Type.uint16, sample.powerW?.clamp(0, 0xfffe)),
      (4, _Type.uint8, sample.cadenceRpm?.clamp(0, 0xfe)),
      (9, _Type.sint16, _scaled(sample.slopePercent, 100)),
      (3, _Type.uint8, sample.heartRateBpm?.clamp(0, 0xfe)),
    ]);
  }
  timerEvent(end, eventStopAll);

  final averageSpeed = _scaled(ride.averageSpeedKmh, 1000 / 3.6);
  final maxSpeed = _scaled(ride.maxSpeedKmh, 1000 / 3.6);

  // lap
  writer.message(19, [
    (254, _Type.uint16, 0),
    (253, _Type.uint32, end),
    (0, _Type.enumeration, eventLap),
    (1, _Type.enumeration, eventStop),
    (2, _Type.uint32, start),
    (7, _Type.uint32, elapsedMs),
    (8, _Type.uint32, timerMs),
    (9, _Type.uint32, distanceCm),
    (13, _Type.uint16, averageSpeed),
    (14, _Type.uint16, maxSpeed),
    (15, _Type.uint8, ride.averageHeartRate?.clamp(0, 0xfe)),
    (16, _Type.uint8, ride.maxHeartRate?.clamp(0, 0xfe)),
    (17, _Type.uint8, ride.averageCadenceRpm),
    (18, _Type.uint8, ride.maxCadenceRpm),
    (19, _Type.uint16, ride.averagePowerW),
    (20, _Type.uint16, ride.maxPowerW),
    (25, _Type.enumeration, cycling),
    (39, _Type.enumeration, indoorCycling),
  ]);
  // session
  writer.message(18, [
    (254, _Type.uint16, 0),
    (253, _Type.uint32, end),
    (0, _Type.enumeration, eventSession),
    (1, _Type.enumeration, eventStop),
    (2, _Type.uint32, start),
    (5, _Type.enumeration, cycling),
    (6, _Type.enumeration, indoorCycling),
    (7, _Type.uint32, elapsedMs),
    (8, _Type.uint32, timerMs),
    (9, _Type.uint32, distanceCm),
    (14, _Type.uint16, averageSpeed),
    (15, _Type.uint16, maxSpeed),
    (16, _Type.uint8, ride.averageHeartRate?.clamp(0, 0xfe)),
    (17, _Type.uint8, ride.maxHeartRate?.clamp(0, 0xfe)),
    (18, _Type.uint8, ride.averageCadenceRpm),
    (19, _Type.uint8, ride.maxCadenceRpm),
    (20, _Type.uint16, ride.averagePowerW),
    (21, _Type.uint16, ride.maxPowerW),
    (25, _Type.uint16, 0),
    (26, _Type.uint16, 1),
  ]);
  // activity
  writer.message(34, [
    (253, _Type.uint32, end),
    (0, _Type.uint32, timerMs),
    (1, _Type.uint16, 1),
    (2, _Type.enumeration, 0),
    (3, _Type.enumeration, eventActivity),
    (4, _Type.enumeration, eventStop),
    (5, _Type.uint32, end + ride.end.toLocal().timeZoneOffset.inSeconds),
  ]);

  final data = writer.data.takeBytes();
  final header = ByteData(14)
    ..setUint8(0, 14)
    ..setUint8(1, 0x10) // protocol 1.0
    ..setUint16(2, 2132, Endian.little) // profile version
    ..setUint32(4, data.length, Endian.little);
  final headerBytes = header.buffer.asUint8List();
  headerBytes.setRange(8, 12, '.FIT'.codeUnits);
  header.setUint16(12, fitCrc(headerBytes.sublist(0, 12)), Endian.little);

  final file = [...headerBytes, ...data];
  final crc = fitCrc(file);
  return Uint8List.fromList([...file, crc & 0xff, crc >> 8]);
}
