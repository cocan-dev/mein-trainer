import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';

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
}
