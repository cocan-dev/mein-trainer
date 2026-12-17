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

/// A file that was picked but cannot be used as it is.
enum BackupProblem { notABackup, newer }

class YourData extends ChangeNotifier {
  YourData({
    required this.settings,
    required this.keeper,
    required this.exporter,
    required this.pick,
    required this.onReset,
    this.tv,
    this.now = DateTime.now,
  });

  final SettingsStore settings;
  final DataKeeper keeper;
  final RideExporter exporter;
  final PickRoute pick;
  final TvLink? tv;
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

  String get backupName {
    final day = now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'col-du-sofa-${day.year}-${two(day.month)}-${two(day.day)}.backup';
  }

  /// True when the rider saved it somewhere.
  Future<bool> save() async =>
      exporter.save(backupName, Uint8List.fromList(await keeper.pack()));

  /// What the rider picked, or null when they backed out. Throws
  /// [BackupProblem] for a file that cannot be used.
  Future<({List<int> bytes, Contents contents})?> choose() async {
    final file = await pick();
    if (file == null) return null;
    try {
      return (bytes: file.bytes, contents: keeper.look(file.bytes));
    } on NotABackup {
      throw BackupProblem.notABackup;
    } on NewerBackup {
      throw BackupProblem.newer;
    }
  }

  Future<void> restore(List<int> bytes) async {
    await keeper.restore(bytes);
    onReset();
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
