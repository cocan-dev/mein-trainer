/// The parts of the Bluetooth Fitness Machine Service (FTMS) this app uses.
library;

import 'dart:typed_data';

import '../trainer/trainer_protocol.dart';

const ftmsService = '00001826-0000-1000-8000-00805f9b34fb';
const indoorBikeDataChar = '00002ad2-0000-1000-8000-00805f9b34fb';
const controlPointChar = '00002ad9-0000-1000-8000-00805f9b34fb';
const machineStatusChar = '00002ada-0000-1000-8000-00805f9b34fb';

/// Returns null if the packet is shorter than its own flags promise.
BikeData? parseBikeData(Uint8List bytes) {
  if (bytes.length < 2) return null;
  final data = ByteData.sublistView(bytes);
  final flags = data.getUint16(0, Endian.little);
  var offset = 2;
  var truncated = false;

  /// Claims the next [size] bytes and returns where they start.
  int? take(bool present, int size) {
    if (!present || truncated) return null;
    if (offset + size > bytes.length) {
      truncated = true;
      return null;
    }
    final start = offset;
    offset += size;
    return start;
  }

  bool has(int bit) => flags & (1 << bit) != 0;

  // Bit 0 is "more data": speed is present when it is NOT set.
  final speed = take(!has(0), 2);
  take(has(1), 2); // average speed
  final cadence = take(has(2), 2);
  take(has(3), 2); // average cadence
  take(has(4), 3); // total distance
  take(has(5), 2); // resistance level
  final power = take(has(6), 2);
  // Nothing after power is used.

  if (truncated) return null;
  return BikeData(
    speedKmh: speed == null ? null : data.getUint16(speed, Endian.little) / 100,
    cadenceRpm: cadence == null
        ? null
        : data.getUint16(cadence, Endian.little) / 2,
    powerW: power == null ? null : data.getInt16(power, Endian.little),
  );
}

/// Commands written to the control point.
abstract final class Command {
  static const requestControlOp = 0x00;
  static const startOp = 0x07;
  static const targetPowerOp = 0x05;
  static const simulationOp = 0x11;

  static Uint8List requestControl() => Uint8List.fromList([requestControlOp]);

  static Uint8List start() => Uint8List.fromList([startOp]);

  /// Tells the trainer what power to hold.
  static Uint8List targetPower(int watts) {
    final data = ByteData(3)
      ..setUint8(0, targetPowerOp)
      ..setInt16(1, watts, Endian.little);
    return data.buffer.asUint8List();
  }

  /// Tells the trainer which road to feel like.
  ///
  /// [rollingResistance] is the tyre coefficient, [windResistance] is in kg/m.
  static Uint8List simulation({
    required double gradePercent,
    double windSpeedMs = 0,
    double rollingResistance = 0.004,
    double windResistance = 0.51,
  }) {
    final data = ByteData(7)
      ..setUint8(0, simulationOp)
      ..setInt16(1, (windSpeedMs * 1000).round(), Endian.little)
      ..setInt16(3, (gradePercent * 100).round(), Endian.little)
      ..setUint8(5, (rollingResistance * 10000).round())
      ..setUint8(6, (windResistance * 100).round());
    return data.buffer.asUint8List();
  }
}

enum CommandResult {
  success,
  notSupported,
  invalidParameter,
  failed,
  controlNotPermitted,
  unknown,
}

/// The trainer's answer to a command.
class CommandResponse {
  const CommandResponse(this.opCode, this.result);

  final int opCode;
  final CommandResult result;
}

CommandResponse? parseCommandResponse(Uint8List bytes) {
  if (bytes.length < 3 || bytes[0] != 0x80) return null;
  final result = switch (bytes[2]) {
    0x01 => CommandResult.success,
    0x02 => CommandResult.notSupported,
    0x03 => CommandResult.invalidParameter,
    0x04 => CommandResult.failed,
    0x05 => CommandResult.controlNotPermitted,
    _ => CommandResult.unknown,
  };
  return CommandResponse(bytes[1], result);
}

/// Machine status value meaning another app or the trainer took control away.
const statusControlLost = 0xff;
