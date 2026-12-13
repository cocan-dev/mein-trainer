/// Turning a GPX file the rider picked into a route to ride.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'gpx.dart';
import 'route_ride.dart';
import 'route_store.dart';
import 'route_track.dart';

/// Anything shorter is not worth riding, and would leave no road to measure a
/// slope on.
const _shortest = 200;

/// The route kept as [stored]. Throws a [FormatException], in words for the
/// rider, when it cannot be ridden.
NamedRoute ownRoute(StoredRoute stored) {
  final track = RouteTrack.fromPoints(parseGpx(stored.gpx));
  if (track.length < _shortest) {
    throw const FormatException('This route is too short to ride.');
  }
  return NamedRoute(stored.id, stored.name, track, level: levelOf(track));
}

/// Reads the picked file and keeps it, named as it names itself or else after
/// the file.
Future<NamedRoute> addRoute(
  RouteStore store,
  String fileName,
  Uint8List bytes,
  DateTime now,
) async {
  final gpx = utf8.decode(bytes, allowMalformed: true);
  final stored = (
    id: 'own-${now.millisecondsSinceEpoch}',
    name:
        gpxName(gpx) ??
        fileName.replaceAll(RegExp(r'\.gpx$', caseSensitive: false), ''),
    gpx: gpx,
  );
  // Read first, so that a file that cannot be ridden is not kept.
  final route = ownRoute(stored);
  await store.add(stored);
  return route;
}
