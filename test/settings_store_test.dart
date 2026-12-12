import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/settings/settings_store.dart';

void main() {
  test('remembers the FTP', () async {
    final directory = await Directory.systemTemp.createTemp('settings');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileSettingsStore(() async => directory);

    expect(await store.readFtp(), isNull);
    await store.writeFtp(230);

    expect(await FileSettingsStore(() async => directory).readFtp(), 230);
  });
}
