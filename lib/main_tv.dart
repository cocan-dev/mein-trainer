/// The app for the TV.
///
///     flutter build apk --release -t lib/main_tv.dart \
///         --target-platform android-arm --android-project-arg=idSuffix=tv
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'tv/tv_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // `--dart-define=STATS=true` writes how many pictures a second to the log.
  if (const bool.fromEnvironment('STATS')) {
    var pictures = 0;
    WidgetsBinding.instance.addTimingsCallback((t) => pictures += t.length);
    Timer.periodic(const Duration(seconds: 10), (_) {
      // ignore: avoid_print
      print('TVSTATS ${pictures / 10} pictures a second');
      pictures = 0;
    });
  }
  final receiver = TvReceiver();
  await receiver.start();
  runApp(
    TvApp(
      messages: receiver.messages,
      connected: receiver.connected,
      keepAwake: (on) => WakelockPlus.toggle(enable: on),
    ),
  );
}
