/// Rides on the phone: one text file each, one line per sample.
///
/// Lines are only ever added, so a ride survives the app or phone stopping in
/// the middle of it. There is no "finished" step that could be missed.
library;

import 'dart:io';

import 'ride.dart';

abstract interface class RideStore {
  /// Adds one sample to the ride, creating it if needed.
  Future<void> append(String id, RideSample sample);

  /// All rides with something in them, newest first.
  Future<List<Ride>> list();

  Future<void> delete(String id);
}

class FileRideStore implements RideStore {
  FileRideStore(this._directory);

  static const _extension = '.ride';

  /// Where the rides go, looked up only when first needed.
  final Future<Directory> Function() _directory;

  @override
  Future<void> append(String id, RideSample sample) async {
    final file = await _file(id);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      encodeSample(sample),
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<List<Ride>> list() async {
    final directory = await _directory();
    if (!await directory.exists()) return [];
    final rides = <Ride>[];
    await for (final entry in directory.list()) {
      final name = entry.uri.pathSegments.last;
      if (entry is! File || !name.endsWith(_extension)) continue;
      final id = name.substring(0, name.length - _extension.length);
      final ride = Ride(id, decodeSamples(await entry.readAsString()));
      if (!ride.isEmpty) rides.add(ride);
    }
    return rides..sort((a, b) => b.start.compareTo(a.start));
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }

  Future<File> _file(String id) async =>
      File('${(await _directory()).path}/$id$_extension');
}

/// `time,power,cadence,speed,distance,slope,afterPause`, empty when unknown.
String encodeSample(RideSample s) =>
    '${s.time.millisecondsSinceEpoch},${s.powerW ?? ''},'
    '${s.cadenceRpm ?? ''},${s.speedKmh?.toStringAsFixed(2) ?? ''},'
    '${s.distanceM.toStringAsFixed(2)},${s.slopePercent},'
    '${s.afterPause ? 1 : 0}\n';

/// Skips a line that was cut off or damaged.
List<RideSample> decodeSamples(String text) {
  final lines = text.split('\n')..removeLast(); // unfinished or empty
  final samples = <RideSample>[];
  for (final line in lines) {
    final parts = line.split(',');
    if (parts.length != 7) continue;
    final time = int.tryParse(parts[0]);
    final distance = double.tryParse(parts[4]);
    final slope = double.tryParse(parts[5]);
    if (time == null || distance == null || slope == null) continue;
    samples.add(
      RideSample(
        time: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
        powerW: int.tryParse(parts[1]),
        cadenceRpm: int.tryParse(parts[2]),
        speedKmh: double.tryParse(parts[3]),
        distanceM: distance,
        slopePercent: slope,
        afterPause: parts[6] == '1',
      ),
    );
  }
  return samples;
}
