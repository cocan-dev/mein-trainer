import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/settings/sharing.dart';
import 'package:mein_trainer/sound/sound_settings.dart';

class MemorySettings implements SettingsStore {
  MemorySettings([this.ftp]);

  int? ftp;
  RiderProfile profile = const RiderProfile();
  final devices = <DeviceRole, FoundDevice?>{};

  @override
  Future<int?> readFtp() async => ftp;

  @override
  Future<void> writeFtp(int? watts) async => ftp = watts;

  @override
  Future<RiderProfile> readProfile() async => profile;

  @override
  Future<void> writeProfile(RiderProfile value) async => profile = value;

  @override
  Future<FoundDevice?> readDevice(DeviceRole role) async => devices[role];

  @override
  Future<void> writeDevice(DeviceRole role, FoundDevice? device) async =>
      devices[role] = device;

  RiderChoice? rider;

  @override
  Future<RiderChoice?> readRider() async => rider;

  @override
  Future<void> writeRider(RiderChoice choice) async => rider = choice;

  bool setupDone = false;

  @override
  Future<bool> readSetupDone() async => setupDone;

  @override
  Future<void> writeSetupDone() async => setupDone = true;

  SoundSettings sound = const SoundSettings();

  @override
  Future<SoundSettings> readSound() async => sound;

  @override
  Future<void> writeSound(SoundSettings value) async => sound = value;

  Sharing? sharing;

  @override
  Future<Sharing?> readSharing() async => sharing;

  @override
  Future<void> writeSharing(Sharing value) async => sharing = value;

  final bests = <String, List<double>>{};

  @override
  Future<List<double>> readBest(String route) async => bests[route] ?? const [];

  @override
  Future<void> writeBest(String route, List<double> splits) async =>
      bests[route] = splits;
}
