/// What the rider has told the app about themselves, kept on the phone.
library;

import 'dart:io';

import '../ble/ble_transport.dart';

/// The devices the app connects to by itself.
enum DeviceRole { trainer, strap }

abstract interface class SettingsStore {
  /// Functional threshold power in watts, or null when never entered.
  Future<int?> readFtp();

  Future<void> writeFtp(int watts);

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
  Future<void> writeFtp(int watts) => _write('ftp', '$watts');

  /// The id on the first line, the name on the second.
  @override
  Future<FoundDevice?> readDevice(DeviceRole role) async {
    final lines = (await _read(role.name))?.split('\n');
    if (lines == null || lines.length < 2 || lines.first.isEmpty) return null;
    return FoundDevice(lines[0], lines[1]);
  }

  @override
  Future<void> writeDevice(DeviceRole role, FoundDevice? device) async {
    if (device != null) {
      return _write(role.name, '${device.id}\n${device.name}');
    }
    final file = await _file(role.name);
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
