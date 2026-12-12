import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/rides/fit.dart';
import 'package:mein_trainer/rides/ride.dart';

import 'ride_samples.dart';

void main() {
  test('uses the published CRC-16/ARC checksum', () {
    expect(fitCrc('123456789'.codeUnits), 0xbb3d);
  });

  test('writes a header, the data and a matching checksum', () {
    final file = encodeFit(Ride('a', [sample(0), sample(1), sample(2)]));
    final view = ByteData.sublistView(file);

    expect(file[0], 14);
    expect(String.fromCharCodes(file.sublist(8, 12)), '.FIT');
    expect(view.getUint32(4, Endian.little), file.length - 16);
    // A file followed by its own CRC checks out as zero.
    expect(fitCrc(file), 0);
  });

  test('refuses a ride with nothing in it', () {
    expect(() => encodeFit(Ride('a', [])), throwsArgumentError);
  });
}
