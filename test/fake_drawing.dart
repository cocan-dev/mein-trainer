/// Stand-ins for the map and the services behind drawing a route.
library;

import 'dart:async';

import 'package:mein_trainer/drawing/place_search.dart';
import 'package:mein_trainer/drawing/road_finder.dart';
import 'package:mein_trainer/ui/route_map.dart';
import 'package:flutter/widgets.dart';

/// Places going north, 1.1 km apart.
Place north(int km) => (lat: 45 + km * 0.01, lon: 6);

class FakeDrawing {
  /// Every question about a road.
  final asked = <List<Place>>[];

  /// Set to make the next road or heights fail.
  bool noRoadThere = false;
  bool noHeights = false;

  /// Set to hold roads back until it completes.
  Completer<void>? hold;

  List<NamedPlace> places = const [];

  /// What the screen last showed on the map.
  late RouteMapView view;

  /// Straight from point to point.
  Future<Road> roads(List<Place> points) async {
    asked.add(List.of(points));
    await hold?.future;
    if (noRoadThere) throw noRoad;
    return (
      legs: [
        for (var i = 1; i < points.length; i++) [points[i - 1], points[i]],
      ],
      stops: points,
    );
  }

  /// A road climbing two metres in a hundred towards the north.
  Future<List<double>> heights(List<Place> places) async {
    if (noHeights) throw StateError('offline');
    return [for (final p in places) 500 + (p.lat - 45) * 110540 * 0.02];
  }

  Future<List<NamedPlace>> search(String name) async => places;

  Widget map(RouteMapView view) {
    this.view = view;
    return const SizedBox.expand();
  }

  Drawing get drawing =>
      Drawing(roads: roads, heights: heights, search: search, map: map);
}
