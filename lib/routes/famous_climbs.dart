/// The real climbs that come with the app. Their files are built from
/// OpenStreetMap roads and Copernicus heights by tool/routes; see
/// assets/routes/README.md for the licences.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import 'gpx.dart';
import 'route_ride.dart';
import 'route_track.dart';

const _climbs = [
  ('alpe-dhuez', "Alpe d'Huez", 'France'),
  ('mont-ventoux', 'Mont Ventoux from Bédoin', 'France'),
  ('tourmalet', 'Col du Tourmalet from Luz', 'France'),
  ('galibier', 'Col du Galibier from Valloire', 'France'),
  ('stelvio', 'Stelvio from Prato', 'Italy'),
  ('mortirolo', 'Mortirolo from Mazzo', 'Italy'),
  ('angliru', 'Angliru', 'Spain'),
  ('sa-calobra', 'Sa Calobra', 'Mallorca'),
  ('transfagarasan', 'Transfăgărășan, north side', 'Romania'),
];

List<NamedRoute>? _loaded;

/// The climbs, read the first time they are asked for.
Future<List<NamedRoute>> loadFamousClimbs() async {
  if (_loaded case final loaded?) return loaded;
  final climbs = <NamedRoute>[];
  for (final (id, name, country) in _climbs) {
    // As bytes: reading a large asset as text leaves the main thread, which
    // never finishes in widget tests.
    final data = await rootBundle.load('assets/routes/$id.gpx');
    final text = utf8.decode(Uint8List.sublistView(data));
    climbs.add(
      NamedRoute(
        id,
        name,
        RouteTrack.fromPoints(parseGpx(text)),
        country: country,
      ),
    );
  }
  return _loaded = climbs;
}
