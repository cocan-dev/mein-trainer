import 'package:mein_trainer/settings/settings_store.dart';

class MemorySettings implements SettingsStore {
  MemorySettings([this.ftp]);

  int? ftp;

  @override
  Future<int?> readFtp() async => ftp;

  @override
  Future<void> writeFtp(int watts) async => ftp = watts;
}
