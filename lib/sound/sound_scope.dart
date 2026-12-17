/// Hands the sound down to the screens that ride.
library;

import 'package:flutter/widgets.dart';

import '../settings/settings_store.dart';
import 'sound_out.dart';
import 'sound_settings.dart';

/// The speaker and what the rider wants from it.
class SoundCenter {
  SoundCenter({required this.out, required this.store}) {
    _load();
  }

  final SoundOut out;
  final SettingsStore store;
  final settings = ValueNotifier(const SoundSettings());

  Future<void> _load() async {
    settings.value = await store.readSound();
  }

  /// Reads what the rider wants again, after their data was replaced or wiped.
  Future<void> reload() => _load();

  Future<void> change(SoundSettings next) async {
    settings.value = next;
    await store.writeSound(next);
  }
}

class SoundScope extends InheritedWidget {
  const SoundScope({super.key, required this.center, required super.child});

  /// Null where nothing is to be heard: a test, or a preview.
  final SoundCenter? center;

  static SoundCenter? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SoundScope>()?.center;

  @override
  bool updateShouldNotify(SoundScope old) => center != old.center;
}
