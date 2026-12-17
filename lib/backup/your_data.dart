/// What the rider can do about their data: keep a copy, bring it back, say
/// what may leave the phone, and wipe it.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../rides/ride_exporter.dart';
import '../routes/pick_gpx.dart';
import '../settings/settings_store.dart';
import '../settings/sharing.dart';
import '../tv/tv_link.dart';
import 'backup.dart';
import 'keeper.dart';
import 'sealed.dart';
import 'secure_screen.dart';

/// A file that was picked but cannot be used as it is.
enum BackupProblem {
  notABackup,
  newer,

  /// What was typed cannot be a key.
  badKey,
}

/// A backup just made and locked, not yet saved. The key is in here and
/// nowhere else: nothing keeps it.
typedef NewBackup = ({
  BackupKey key,
  String name,
  List<int> bytes,
  Contents contents,
});

/// A file the rider picked. [keyId] is the name of the key it needs, or null
/// for an old backup that was not locked, which has its [contents] to show.
typedef ChosenBackup = ({
  List<int> bytes,
  String name,
  String? keyId,
  Contents? contents,
});

class YourData extends ChangeNotifier {
  YourData({
    required this.settings,
    required this.keeper,
    required this.exporter,
    required this.pick,
    required this.onReset,
    this.tv,
    this.secure = const PlainScreen(),
    this.now = DateTime.now,
  });

  final SettingsStore settings;
  final DataKeeper keeper;
  final RideExporter exporter;
  final PickRoute pick;
  final TvLink? tv;
  final SecureScreen secure;
  final DateTime Function() now;

  /// The data under the app changed, so what it shows must be read again.
  final VoidCallback onReset;

  Sharing _sharing = const Sharing();
  Sharing get sharing => _sharing;

  Future<void> load() async {
    try {
      _sharing = await settings.readSharing() ?? const Sharing();
    } catch (error) {
      debugPrint('Reading what may leave the phone failed: $error');
    }
    notifyListeners();
  }

  Future<void> _set(Sharing sharing) async {
    _sharing = sharing;
    notifyListeners();
    try {
      await settings.writeSharing(sharing);
    } catch (error) {
      debugPrint('Saving what may leave the phone failed: $error');
    }
  }

  Future<void> setWeather(bool on) => _set(_sharing.copyWith(weather: on));

  /// Turning the TV off also lets go of it.
  Future<void> setTv(bool on) {
    if (!on) tv?.stop();
    return _set(_sharing.copyWith(tv: on));
  }

  /// The name of a backup file: the day, and the name of its key.
  String backupName(String keyId) {
    final day = now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'col-du-sofa-${day.year}-${two(day.month)}-${two(day.day)}-$keyId'
        '.backup';
  }

  /// Packs what the phone keeps and locks it with a key made for it alone.
  Future<NewBackup> makeBackup() async {
    final key = BackupKey.generate();
    final plain = await keeper.pack();
    return (
      key: key,
      name: backupName(key.id),
      bytes: await seal(plain, key),
      contents: keeper.look(plain),
    );
  }

  /// True when the rider saved it somewhere.
  Future<bool> saveBackup(NewBackup backup) =>
      exporter.save(backup.name, Uint8List.fromList(backup.bytes));

  /// What the rider picked, or null when they backed out. Throws
  /// [BackupProblem] for a file that cannot be used.
  Future<ChosenBackup?> choose() async {
    final file = await pick();
    if (file == null) return null;
    try {
      if (isSealed(file.bytes)) {
        return (
          bytes: file.bytes,
          name: file.name,
          keyId: sealedId(file.bytes),
          contents: null,
        );
      }
      // The first backups were not locked.
      return (
        bytes: file.bytes,
        name: file.name,
        keyId: null,
        contents: keeper.look(file.bytes),
      );
    } on NotABackup {
      throw BackupProblem.notABackup;
    } on NewerBackup {
      throw BackupProblem.newer;
    }
  }

  /// Opens a locked backup with what the rider typed as its key. Throws
  /// [BackupProblem.badKey], [WrongKey] for another key, or [DamagedBackup].
  Future<({List<int> plain, Contents contents})> open(
    ChosenBackup chosen,
    String keyText,
  ) async {
    final key = BackupKey.parse(keyText);
    if (key == null) throw BackupProblem.badKey;
    final plain = await unseal(chosen.bytes, key);
    try {
      return (plain: plain, contents: keeper.look(plain));
    } on NotABackup {
      throw const DamagedBackup();
    }
  }

  Future<void> restore(List<int> bytes) async {
    await keeper.restore(bytes);
    onReset();
  }

  /// The TVs this phone is paired with, by their ids.
  Future<List<String>> pairedTvs() async => await tv?.pairedTvs() ?? const [];

  /// Lets a TV go. A new code is needed to use it again.
  Future<void> forgetTv(String id) async {
    await tv?.forget(id);
    notifyListeners();
  }

  /// Everything, also the keys to the TV.
  Future<void> eraseAll() async {
    tv?.stop();
    await keeper.erase();
    _sharing = const Sharing();
    notifyListeners();
    onReset();
  }
}

/// Hands [YourData] down. Without one the app offers nothing about it.
class DataScope extends InheritedWidget {
  const DataScope({super.key, required this.data, required super.child});

  final YourData? data;

  static YourData? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DataScope>()?.data;

  @override
  bool updateShouldNotify(DataScope old) => data != old.data;
}
