/// The app for the TV.
///
///     flutter build apk --release -t lib/main_tv.dart \
///         --target-platform android-arm --android-project-arg=idSuffix=tv
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'tv/tv_app.dart';
import 'tv/tv_message.dart';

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
  final receiver = TvReceiver(
    known: _phones,
    keep: (key) async {
      final keys = {...await _phones(), key};
      await (await _phonesFile()).writeAsString(keys.join('\n'), flush: true);
    },
    closeApp: _putAway,
  );
  await receiver.start();
  runApp(
    TvApp(
      messages: receiver.messages,
      connected: receiver.connected,
      asking: receiver.asking,
      keepAwake: (on) => WakelockPlus.toggle(enable: on),
    ),
  );
}

Future<File> _phonesFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/phones');

Future<Set<String>> _phones() async {
  final file = await _phonesFile();
  if (!await file.exists()) return {};
  return {
    for (final line in await file.readAsLines())
      if (line.trim().isNotEmpty) line.trim(),
  };
}

/// Asks the app's own service to put it away. The service listens to this
/// only from the TV itself.
Future<void> _putAway() async {
  final client = HttpClient();
  try {
    final request = await client.get('127.0.0.1', tvWakePort, '/close');
    await (await request.close()).drain<void>();
  } on Exception catch (error) {
    debugPrint('Putting the app away failed: $error');
  } finally {
    client.close();
  }
}
