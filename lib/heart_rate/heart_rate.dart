/// The standard Bluetooth Heart Rate service, which nearly every strap offers.
library;

import 'dart:typed_data';

const heartRateService = '0000180d-0000-1000-8000-00805f9b34fb';
const heartRateChar = '00002a37-0000-1000-8000-00805f9b34fb';

/// Beats per minute from a measurement, or null when the strap has no reading.
int? parseHeartRate(Uint8List value) {
  if (value.length < 2) return null;
  final flags = value[0];
  // The strap can tell whether it touches skin, and says that it does not.
  if (flags & 0x04 != 0 && flags & 0x02 == 0) return null;
  final wide = flags & 0x01 != 0;
  if (wide && value.length < 3) return null;
  final bpm = wide ? value[1] | value[2] << 8 : value[1];
  return bpm == 0 ? null : bpm;
}
