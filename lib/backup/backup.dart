/// Everything the rider would miss on a new phone, in one file: rides, their
/// own routes, the profile and their best times.
///
/// The file is gzipped JSON holding the app's own text files by name. What
/// belongs to this phone only stays out of it: the trainer and strap it
/// connects to, and the keys it has with a TV.
library;

import 'dart:convert';
import 'dart:io';

/// Thrown for a file that is not a backup of this app.
class NotABackup implements Exception {
  const NotABackup();
}

/// Thrown for a backup made by a newer app than this one.
class NewerBackup implements Exception {
  const NewerBackup();
}

const _version = 1;

final _belongs = [
  RegExp(r'^rides/[^/\\]+\.(ride|name)$'),
  RegExp(r'^routes/[^/\\]+\.route$'),
  RegExp(r'^(ftp|profile|rider|setup)$'),
  RegExp(r'^best-[^/\\]+$'),
];

bool _isKept(String name) =>
    !name.contains('..') && _belongs.any((kind) => kind.hasMatch(name));

/// A backup that has been read and checked, and not yet put anywhere.
class Backup {
  Backup._(this._files);

  factory Backup.read(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(gzip.decode(bytes)));
    } on FormatException {
      throw const NotABackup();
    }
    if (json case {'backup': final int version, 'files': final Map files}) {
      if (version > _version) throw const NewerBackup();
      final kept = <String, String>{};
      for (final MapEntry(:key, :value) in files.entries) {
        if (key is! String || value is! String || !_isKept(key)) {
          throw const NotABackup();
        }
        kept[key] = value;
      }
      return Backup._(kept);
    }
    throw const NotABackup();
  }

  final Map<String, String> _files;

  int get rides => _files.keys.where((n) => n.endsWith('.ride')).length;

  int get routes => _files.keys.where((n) => n.endsWith('.route')).length;

  /// Puts it into the app's folder. Rides and routes already there stay; the
  /// profile becomes the one from the backup.
  Future<void> restoreInto(Directory app) async {
    for (final MapEntry(key: name, value: text) in _files.entries) {
      final file = File('${app.path}/$name');
      await file.parent.create(recursive: true);
      // Written beside it first, so that a phone dying half way through
      // leaves the old file or the new one.
      final beside = File('${file.path}.new');
      await beside.writeAsString(text, flush: true);
      await beside.rename(file.path);
    }
  }
}

/// The backup of what is in the app's folder.
Future<List<int>> packBackup(Directory app) async {
  final files = <String, String>{};
  if (await app.exists()) {
    await for (final entry in app.list(recursive: true)) {
      if (entry is! File) continue;
      final name = entry.path
          .substring(app.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (_isKept(name)) files[name] = await entry.readAsString();
    }
  }
  return gzip.encode(
    utf8.encode(jsonEncode({'backup': _version, 'files': files})),
  );
}

/// Takes away everything the app has kept, also what a backup leaves out.
Future<void> eraseEverything(Directory app) async {
  final ours = [
    'rides',
    'routes',
    'ftp',
    'profile',
    'rider',
    'setup',
    'trainer',
    'strap',
    'tv',
    'tv-key',
    'tv-keys',
    'tv-paired',
    'sharing',
  ];
  if (!await app.exists()) return;
  await for (final entry in app.list()) {
    final name = entry.path.split(RegExp(r'[/\\]')).last;
    if (ours.contains(name) || name.startsWith('best-')) {
      await entry.delete(recursive: true);
    }
  }
}
