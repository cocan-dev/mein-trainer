/// The routes the rider added, kept on the phone: one file each, the name on
/// the first line and the GPX file as it was after it.
library;

import 'dart:io';

/// A route as it is kept.
typedef StoredRoute = ({String id, String name, String gpx});

abstract interface class RouteStore {
  /// The newest first. Their ids begin with the time they were added.
  Future<List<StoredRoute>> list();

  Future<void> add(StoredRoute route);

  Future<void> delete(String id);
}

class FileRouteStore implements RouteStore {
  FileRouteStore(this._directory);

  static const _ending = '.route';

  /// Where the routes go, looked up only when first needed.
  final Future<Directory> Function() _directory;

  @override
  Future<List<StoredRoute>> list() async {
    final directory = await _directory();
    if (!await directory.exists()) return [];
    final routes = <StoredRoute>[];
    await for (final entry in directory.list()) {
      final file = entry.uri.pathSegments.last;
      if (entry is! File || !file.endsWith(_ending)) continue;
      final text = await entry.readAsString();
      final at = text.indexOf('\n');
      if (at < 0) continue;
      routes.add((
        id: file.substring(0, file.length - _ending.length),
        name: text.substring(0, at),
        gpx: text.substring(at + 1),
      ));
    }
    return routes..sort((a, b) => b.id.compareTo(a.id));
  }

  @override
  Future<void> add(StoredRoute route) async {
    final file = await _file(route.id);
    await file.parent.create(recursive: true);
    await file.writeAsString('${route.name}\n${route.gpx}', flush: true);
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }

  Future<File> _file(String id) async =>
      File('${(await _directory()).path}/$id$_ending');
}
