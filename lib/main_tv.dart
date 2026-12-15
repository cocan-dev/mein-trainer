/// The app for the TV.
///
///     flutter build apk --release -t lib/main_tv.dart \
///         --target-platform android-arm --android-project-arg=idSuffix=tv
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'tv/tv_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
