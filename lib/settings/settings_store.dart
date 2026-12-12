/// What the rider has told the app about themselves, kept on the phone.
library;

import 'dart:io';

import '../ble/ble_transport.dart';
import 'rider_profile.dart';

/// The devices the app connects to by itself.
enum DeviceRole { trainer, strap }

abstract interface class SettingsStore {
  /// Functional threshold power in watts, or null when never entered.
  Future<int?> readFtp();

  /// Null clears it.
  Future<void> writeFtp(int? watts);

  /// Empty when never entered.
  Future<RiderProfile> readProfile();

  Future<void> writeProfile(RiderProfile profile);

  Future<FoundDevice?> readDevice(DeviceRole role);

  /// Null forgets the device.
  Future<void> writeDevice(DeviceRole role, FoundDevice? device);
}

class FileSettingsStore implements SettingsStore {
  FileSettingsStore(this._directory);

  final Future<Directory> Function() _directory;

  @override
  Future<int?> readFtp() async => int.tryParse((await _read('ftp')) ?? '');

  @override
  Future<void> writeFtp(int? watts) =>
      watts == null ? _delete('ftp') : _write('ftp', '$watts');

  /// One `name=value` line for each part that is known.
  @override
  Future<RiderProfile> readProfile() async {
    final values = <String, String>{};
    for (final line in ((await _read('profile')) ?? '').split('\n')) {
      final at = line.indexOf('=');
      if (at > 0) values[line.substring(0, at)] = line.substring(at + 1).trim();
    }
    return RiderProfile(
      weightKg: double.tryParse(values['weight'] ?? ''),
      age: int.tryParse(values['age'] ?? ''),
      maxHeartRate: int.tryParse(values['maxHeartRate'] ?? ''),
    );
  }

  @override
  Future<void> writeProfile(RiderProfile profile) => _write(
    'profile',
    [
      if (profile.weightKg != null) 'weight=${profile.weightKg}',
      if (profile.age != null) 'age=${profile.age}',
      if (profile.maxHeartRate != null) 'maxHeartRate=${profile.maxHeartRate}',
    ].join('\n'),
  );

  /// The id on the first line, the name on the second.
  @override
  Future<FoundDevice?> readDevice(DeviceRole role) async {
    final lines = (await _read(role.name))?.split('\n');
    if (lines == null || lines.length < 2 || lines.first.isEmpty) return null;
    return FoundDevice(lines[0], lines[1]);
  }

  @override
  Future<void> writeDevice(DeviceRole role, FoundDevice? device) async {
    if (device == null) return _delete(role.name);
    await _write(role.name, '${device.id}\n${device.name}');
  }

  Future<void> _delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }

  Future<String?> _read(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    return (await file.readAsString()).trim();
  }

  Future<void> _write(String name, String text) async {
    final file = await _file(name);
    await file.parent.create(recursive: true);
    await file.writeAsString(text, flush: true);
  }

  Future<File> _file(String name) async =>
      File('${(await _directory()).path}/$name');
}
