/// The real routes that come with the app: three lengths of each level. Their
/// files are built from OpenStreetMap roads and Copernicus heights by
/// tool/routes; see assets/routes/README.md for the licences.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'gpx.dart';
import 'route_ride.dart';
import 'route_track.dart';

/// One entry of the list. [route] is null while its file is not in the app.
typedef FamousRoute = ({
  String id,
  String name,
  String place,
  RouteLevel level,
  int about,
  NamedRoute? route,
});

/// id, name, place, level and about how many kilometres.
const _catalogue = [
  ('danube-island', 'Danube Island', 'Vienna', RouteLevel.easy, 20),
  ('roubaix', 'Paris–Roubaix finale', 'France', RouteLevel.easy, 60),
  ('venice-jesolo', 'Venice–Jesolo', 'Italy', RouteLevel.easy, 90),
  ('san-remo', 'Milan–San Remo finale', 'Italy', RouteLevel.medium, 27),
  ('flanders', 'Flanders cobbled hills', 'Belgium', RouteLevel.medium, 60),
  ('zell-am-see', 'Zell am See', 'Austria', RouteLevel.medium, 90),
  ('mont-ventoux', 'Mont Ventoux from Bédoin', 'France', RouteLevel.hard, 21),
  ('sella-ronda', 'Sella Ronda', 'Italy', RouteLevel.hard, 53),
  ('maratona', 'Maratona dles Dolomites', 'Italy', RouteLevel.hard, 106),
];

List<FamousRoute>? _loaded;

/// The list, the files read the first time it is asked for.
Future<List<FamousRoute>> loadFamousRoutes() async {
  if (_loaded case final loaded?) return loaded;
  final routes = <FamousRoute>[];
  for (final (id, name, place, level, about) in _catalogue) {
    NamedRoute? route;
    try {
      // As bytes: reading a large asset as text leaves the main thread, which
      // never finishes in widget tests.
      final data = await rootBundle.load('assets/routes/$id.gpx');
      final text = utf8.decode(Uint8List.sublistView(data));
      route = NamedRoute(
        id,
        name,
        RouteTrack.fromPoints(parseGpx(text)),
        country: place,
        level: level,
      );
    } on FlutterError {
      // Not built yet.
    }
    routes.add((
      id: id,
      name: name,
      place: place,
      level: level,
      about: about,
      route: route,
    ));
  }
  return _loaded = routes;
}
