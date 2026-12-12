import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ftms/ftms.dart';

Uint8List bytes(List<int> values) => Uint8List.fromList(values);

void main() {
  group('Indoor Bike Data', () {
    test('reads speed, cadence and power', () {
      // Flags 0x0044: cadence and power; speed because "more data" is off.
      final data = parseBikeData(
        bytes([0x44, 0x00, 0xc4, 0x09, 0xb4, 0x00, 0xfa, 0x00]),
      )!;
      expect(data.speedKmh, 25.0);
      expect(data.cadenceRpm, 90);
      expect(data.powerW, 250);
    });

    test('skips the fields in between', () {
      // Speed, average speed, cadence, average cadence, distance, resistance,
      // power.
      final data = parseBikeData(
        bytes([
          0x7e, 0x00, //
          0xe8, 0x03, // speed 10.00
          0x11, 0x11,
          0x78, 0x00, // cadence 60
          0x22, 0x22,
          0x33, 0x33, 0x33,
          0x44, 0x44,
          0x2c, 0x01, // power 300
        ]),
      )!;
      expect(data.speedKmh, 10);
      expect(data.cadenceRpm, 60);
      expect(data.powerW, 300);
    });

    test('leaves out speed when more data follows', () {
      final data = parseBikeData(bytes([0x41, 0x00, 0x64, 0x00]))!;
      expect(data.speedKmh, isNull);
      expect(data.cadenceRpm, isNull);
      expect(data.powerW, 100);
    });

    test('rejects a cut-off packet', () {
      expect(parseBikeData(bytes([0x44, 0x00, 0xc4])), isNull);
      expect(parseBikeData(bytes([0x44])), isNull);
    });
  });

  group('commands', () {
    test('encodes an uphill', () {
      expect(Command.simulation(gradePercent: 5.5), [
        0x11, 0x00, 0x00, // no wind
        0x26, 0x02, // 550
        40, 51,
      ]);
    });

    test('encodes a downhill as a negative number', () {
      final command = Command.simulation(gradePercent: -3);
      expect(command.sublist(3, 5), [0xd4, 0xfe]);
    });

    test('reads the trainer answer', () {
      final response = parseCommandResponse(bytes([0x80, 0x11, 0x05]))!;
      expect(response.opCode, 0x11);
      expect(response.result, CommandResult.controlNotPermitted);
      expect(parseCommandResponse(bytes([0x11, 0x00, 0x01])), isNull);
    });
  });
}
