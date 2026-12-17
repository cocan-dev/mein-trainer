/// What the rider has told the app about themselves, kept on the phone.
library;

import 'dart:io';

import '../ble/ble_transport.dart';
import 'rider_choice.dart';
import 'rider_profile.dart';
import '../sound/sound_settings.dart';
import 'sharing.dart';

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

  /// Null when never picked.
  Future<RiderChoice?> readRider();

  Future<void> writeRider(RiderChoice choice);

  /// Whether the first-time setup has been gone through.
  Future<bool> readSetupDone();

  Future<void> writeSetupDone();

  /// What the rider lets the app send away; null when they were never asked.
  Future<Sharing?> readSharing();

  Future<void> writeSharing(Sharing sharing);

  /// What the rider wants to hear; all of it, until they say otherwise.
  Future<SoundSettings> readSound();

  Future<void> writeSound(SoundSettings sound);

  /// The times of the best ride on a route, empty before there is one.
  Future<List<double>> readBest(String route);

  Future<void> writeBest(String route, List<double> splits);
}

extension SaveProfile on SettingsStore {
  /// Saves the profile, and makes the rider on the road match its sex.
  Future<void> saveProfile(RiderProfile profile) async {
    await writeProfile(profile);
    if (profile.sex == null) return;
    final rider = await readRider() ?? const RiderChoice();
    await writeRider(rider.forSex(profile.sex));
  }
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
      sex: Sex.values.asNameMap()[values['sex']],
      weightKg: double.tryParse(values['weight'] ?? ''),
      age: int.tryParse(values['age'] ?? ''),
      maxHeartRate: int.tryParse(values['maxHeartRate'] ?? ''),
    );
  }

  @override
  Future<void> writeProfile(RiderProfile profile) => _write(
    'profile',
    [
      if (profile.sex != null) 'sex=${profile.sex!.name}',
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

  /// The rider's id on the first line, the jersey's color on the second.
  @override
  Future<RiderChoice?> readRider() async {
    final lines = (await _read('rider'))?.split('\n');
    if (lines == null || lines.first.isEmpty) return null;
    return RiderChoice(
      lines.first,
      lines.length > 1 ? int.tryParse(lines[1]) : null,
    );
  }

  @override
  Future<void> writeRider(RiderChoice choice) => _write(
    'rider',
    [choice.look, if (choice.jersey != null) '${choice.jersey}'].join('\n'),
  );

  @override
  Future<bool> readSetupDone() async => await _read('setup') != null;

  @override
  Future<void> writeSetupDone() => _write('setup', 'done');

  @override
  Future<Sharing?> readSharing() async {
    final text = await _read('sharing');
    return text == null ? null : Sharing.fromText(text);
  }

  @override
  Future<void> writeSharing(Sharing sharing) =>
      _write('sharing', sharing.toText());

  @override
  Future<SoundSettings> readSound() async {
    final text = await _read('sound');
    return text == null ? const SoundSettings() : SoundSettings.fromText(text);
  }

  @override
  Future<void> writeSound(SoundSettings sound) =>
      _write('sound', sound.toText());

  @override
  Future<List<double>> readBest(String route) async => [
    for (final line in ((await _read('best-$route')) ?? '').split('\n'))
      ?double.tryParse(line),
  ];

  @override
  Future<void> writeBest(String route, List<double> splits) =>
      _write('best-$route', splits.join('\n'));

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
