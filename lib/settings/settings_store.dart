/// What the rider has told the app about themselves, kept on the phone.
library;

import 'dart:io';

abstract interface class SettingsStore {
  /// Functional threshold power in watts, or null when never entered.
  Future<int?> readFtp();

  Future<void> writeFtp(int watts);
}

class FileSettingsStore implements SettingsStore {
  FileSettingsStore(this._directory);

  final Future<Directory> Function() _directory;

  @override
  Future<int?> readFtp() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return int.tryParse((await file.readAsString()).trim());
  }

  @override
  Future<void> writeFtp(int watts) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString('$watts', flush: true);
  }

  Future<File> _file() async => File('${(await _directory()).path}/ftp');
}
