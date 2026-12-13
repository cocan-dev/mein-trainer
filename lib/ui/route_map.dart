/// What the drawing screen needs from a map and from the services behind it, so
/// that tests can stand in for all of them.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../drawing/heights.dart';
import '../drawing/place_search.dart';
import '../drawing/road_finder.dart';

/// Where the map should look: at one place from nearer or farther, or at all
/// of several. A new one moves the map, even to the same places.
class MapAim {
  MapAim(this.places, {this.zoom = 12});

  final List<Place> places;

  /// For a single place; larger is nearer.
  final double zoom;
}

/// What the map shows, and what the rider does on it.
class RouteMapView {
  const RouteMapView({
    required this.points,
    required this.legs,
    required this.selected,
    required this.aim,
    required this.onTap,
    required this.onTapPoint,
    required this.onMovePoint,
    required this.onLeg,
  });

  final List<Place> points;

  /// The road from each point to the next.
  final List<List<Place>> legs;
  final int? selected;
  final ValueListenable<MapAim> aim;

  /// A tap on neither a point nor the road.
  final void Function(Place) onTap;
  final void Function(int point) onTapPoint;
  final void Function(int point, Place to) onMovePoint;

  /// The road between two points was tapped, or dragged to another place.
  final void Function(int leg, Place) onLeg;
}

typedef RouteMapBuilder = Widget Function(RouteMapView view);

/// Everything drawing a route needs.
class Drawing {
  const Drawing({
    required this.roads,
    required this.heights,
    required this.search,
    required this.map,
  });

  final RoadFinder roads;
  final HeightFinder heights;
  final PlaceSearch search;
  final RouteMapBuilder map;
}
