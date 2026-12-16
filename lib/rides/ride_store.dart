/// Rides on the phone: one text file each, one line per sample.
///
/// Lines are only ever added, so a recording survives the app or phone stopping
/// in the middle of it. It stays marked as not saved until the rider keeps it.
library;

import 'dart:io';

import 'ride.dart';

abstract interface class RideStore {
  /// Adds one sample to a recording, creating it if needed.
  Future<void> append(String id, RideSample sample);

  /// Writes down what the recording is of.
  Future<void> label(String id, RideLabel label);

  /// Keeps a recording for good.
  Future<void> save(String id);

  /// Saved rides and interrupted recordings, newest first.
  Future<List<Ride>> list();

  Future<void> delete(String id);
}

class FileRideStore implements RideStore {
  FileRideStore(this._directory);

  static const _saved = '.ride';
  static const _unsaved = '.part';
  static const _label = '.name';

  /// Where the rides go, looked up only when first needed.
  final Future<Directory> Function() _directory;

  @override
  Future<void> append(String id, RideSample sample) async {
    final file = await _file(id, _unsaved);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      encodeSample(sample),
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<void> label(String id, RideLabel label) async {
    final file = await _file(id, _label);
    await file.parent.create(recursive: true);
    await file.writeAsString('${label.kind.name}\n${label.name}', flush: true);
  }

  Future<RideLabel?> _readLabel(String id) async {
    try {
      final file = await _file(id, _label);
      if (!await file.exists()) return null;
      return decodeLabel(await file.readAsString());
    } catch (_) {
      // A ride without its name is still a ride.
      return null;
    }
  }

  @override
  Future<void> save(String id) async {
    final file = await _file(id, _unsaved);
    await file.rename((await _file(id, _saved)).path);
  }

  @override
  Future<List<Ride>> list() async {
    final directory = await _directory();
    if (!await directory.exists()) return [];
    final rides = <Ride>[];
    await for (final entry in directory.list()) {
      final name = entry.uri.pathSegments.last;
      final saved = name.endsWith(_saved);
      if (entry is! File || !(saved || name.endsWith(_unsaved))) continue;
      final id = name.substring(0, name.lastIndexOf('.'));
      final ride = Ride(
        id,
        decodeSamples(await entry.readAsString()),
        saved: saved,
        label: await _readLabel(id),
      );
      if (!ride.isEmpty) rides.add(ride);
    }
    return rides..sort((a, b) => b.start.compareTo(a.start));
  }

  @override
  Future<void> delete(String id) async {
    for (final extension in [_saved, _unsaved, _label]) {
      final file = await _file(id, extension);
      if (await file.exists()) await file.delete();
    }
  }

  Future<File> _file(String id, String extension) async =>
      File('${(await _directory()).path}/$id$extension');
}

/// Null when the text is not a label.
RideLabel? decodeLabel(String text) {
  final line = text.indexOf('\n');
  if (line < 0) return null;
  final kind = RideKind.values.asNameMap()[text.substring(0, line)];
  final name = text.substring(line + 1).trim();
  return kind == null || name.isEmpty ? null : (kind: kind, name: name);
}

/// `time,power,cadence,speed,distance,slope,afterPause,heartRate`, empty when
/// unknown.
String encodeSample(RideSample s) =>
    '${s.time.millisecondsSinceEpoch},${s.powerW ?? ''},'
    '${s.cadenceRpm ?? ''},${s.speedKmh?.toStringAsFixed(2) ?? ''},'
    '${s.distanceM.toStringAsFixed(2)},${s.slopePercent},'
    '${s.afterPause ? 1 : 0},${s.heartRateBpm ?? ''}\n';

/// Skips a line that was cut off or damaged.
List<RideSample> decodeSamples(String text) {
  final lines = text.split('\n')..removeLast(); // unfinished or empty
  final samples = <RideSample>[];
  for (final line in lines) {
    final parts = line.split(',');
    // Rides from before heart rate have one value less.
    if (parts.length != 7 && parts.length != 8) continue;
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
        heartRateBpm: parts.length > 7 ? int.tryParse(parts[7]) : null,
      ),
    );
  }
  return samples;
}
