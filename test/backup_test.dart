import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/backup/backup.dart';

void main() {
  late Directory old, fresh;

  setUp(() async {
    old = await Directory.systemTemp.createTemp('backup-old');
    fresh = await Directory.systemTemp.createTemp('backup-fresh');
  });

  tearDown(() async {
    await old.delete(recursive: true);
    await fresh.delete(recursive: true);
  });

  Future<void> put(Directory app, String name, String text) async {
    final file = File('${app.path}/$name');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  String? read(Directory app, String name) {
    final file = File('${app.path}/$name');
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  List<int> made(Map<String, Object?> files, {int version = 1}) =>
      gzip.encode(utf8.encode(jsonEncode({'backup': version, 'files': files})));

  test('what a rider would miss arrives on the new phone', () async {
    final mine = {
      'rides/a.ride': '1,200,90,30.00,8.00,0,0,140\n',
      'rides/a.name': 'route\nAlpe d’Huez',
      'routes/b.route': 'Home loop\n<gpx></gpx>',
      'ftp': '240',
      'profile': 'sex=male\nweight=82.0',
      'rider': 'm-climber',
      'setup': 'done',
      'best-alpe': '1.5\n3.0',
    };
    for (final MapEntry(:key, :value) in mine.entries) {
      await put(old, key, value);
    }

    final backup = Backup.read(await packBackup(old));
    expect(backup.rides, 1);
    expect(backup.routes, 1);
    await backup.restoreInto(fresh);

    for (final MapEntry(:key, :value) in mine.entries) {
      expect(read(fresh, key), value, reason: key);
    }
  });

  test('keys, devices and unfinished rides stay out of it', () async {
    for (final name in [
      'tv',
      'tv-key',
      'tv-paired',
      'trainer',
      'strap',
      'rides/c.part',
    ]) {
      await put(old, name, 'mine');
    }
    await Backup.read(await packBackup(old)).restoreInto(fresh);
    expect(fresh.listSync(), isEmpty);
  });

  test('rides already on the phone stay', () async {
    await put(fresh, 'rides/new.ride', 'today');
    await put(old, 'rides/a.ride', 'last year');
    await Backup.read(await packBackup(old)).restoreInto(fresh);
    expect(read(fresh, 'rides/new.ride'), 'today');
    expect(read(fresh, 'rides/a.ride'), 'last year');
  });

  test('some other file is not a backup', () {
    for (final bytes in [
      utf8.encode('holiday photos'),
      gzip.encode(utf8.encode('not json')),
      gzip.encode(utf8.encode('{"hello": 1}')),
    ]) {
      expect(() => Backup.read(bytes), throwsA(isA<NotABackup>()));
    }
  });

  test('a file cannot write outside what a backup holds', () {
    for (final name in [
      '../escape',
      'rides/../../escape.ride',
      r'rides/..\..\escape.ride',
      '/etc/passwd',
      'tv-key',
      'best-../x',
    ]) {
      expect(
        () => Backup.read(made({name: 'x'})),
        throwsA(isA<NotABackup>()),
        reason: name,
      );
    }
  });

  test('a backup from a newer app is said to be one', () {
    expect(
      () => Backup.read(made({}, version: 2)),
      throwsA(isA<NewerBackup>()),
    );
  });

  test('deleting everything leaves nothing of the rider', () async {
    for (final name in [
      'rides/a.ride',
      'rides/c.part',
      'routes/b.route',
      'ftp',
      'profile',
      'rider',
      'setup',
      'best-alpe',
      'trainer',
      'strap',
      'tv',
      'tv-key',
      'tv-paired',
    ]) {
      await put(old, name, 'mine');
    }
    await put(old, 'someone-elses', 'keep');
    await eraseEverything(old);
    expect(old.listSync().map((e) => e.path.split(RegExp(r'[/\\]')).last), [
      'someone-elses',
    ]);
  });
}
