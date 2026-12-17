/// Where the app keeps the rider's data, as far as saving it, bringing it back
/// and wiping it goes.
library;

import 'dart:io';

import 'backup.dart';

/// What a backup file holds.
typedef Contents = ({int rides, int routes});

abstract interface class DataKeeper {
  /// The backup file's bytes.
  Future<List<int>> pack();

  /// Checks a file without using it; throws [NotABackup] or [NewerBackup].
  Contents look(List<int> bytes);

  /// Puts what [look] approved back.
  Future<void> restore(List<int> bytes);

  /// Takes everything away that the app has kept.
  Future<void> erase();
}

/// The files in the app's own folder.
class FolderKeeper implements DataKeeper {
  const FolderKeeper(this._directory);

  final Future<Directory> Function() _directory;

  @override
  Future<List<int>> pack() async => packBackup(await _directory());

  @override
  Contents look(List<int> bytes) {
    final backup = Backup.read(bytes);
    return (rides: backup.rides, routes: backup.routes);
  }

  @override
  Future<void> restore(List<int> bytes) async =>
      Backup.read(bytes).restoreInto(await _directory());

  @override
  Future<void> erase() async => eraseEverything(await _directory());
}
