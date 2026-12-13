/// Finding the road for a bicycle between places, from the OpenStreetMap
/// routing server run by FOSSGIS. Its rules: one request a second at most, no
/// heavy use, and an app must say which it is.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// A spot on earth.
typedef Place = ({double lat, double lon});

/// The road through a number of places: one stretch from each to the next, and
/// the places as they lie on the road.
typedef Road = ({List<List<Place>> legs, List<Place> stops});

/// Finds the road through two places or more. Throws a [RoadException] when it
/// cannot.
typedef RoadFinder = Future<Road> Function(List<Place> places);

/// Why there is no road, in words for the rider.
class RoadException implements Exception {
  const RoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

const noRoad = RoadException('No road found there.');
const noService = RoadException(
  'Could not look for the road. Is there internet?',
);

/// How the app names itself to the services it asks. A browser does not let a
/// page do that.
const Map<String, String> appHeaders = kIsWeb
    ? {}
    : {'User-Agent': 'MeinTrainer/1.1'};

Uri roadUri(List<Place> places) => Uri.https(
  'routing.openstreetmap.de',
  '/routed-bike/route/v1/driving/'
      '${places.map((p) => '${p.lon.toStringAsFixed(5)},'
          '${p.lat.toStringAsFixed(5)}').join(';')}',
  {
    'overview': 'false',
    // The road of each stretch comes with its steps.
    'steps': 'true',
    'geometries': 'geojson',
    // A point at the end of a dead end means turning round there.
    'continue_straight': 'false',
  },
);

/// Throws a [RoadException] when [body] holds no road.
Road parseRoad(String body) {
  try {
    final answer = jsonDecode(body) as Map<String, dynamic>;
    if (answer['code'] != 'Ok') throw noRoad;
    Place place(Object? pair) {
      final [lon, lat] = (pair as List).cast<num>();
      return (lat: lat.toDouble(), lon: lon.toDouble());
    }

    final route = (answer['routes'] as List).first as Map<String, dynamic>;
    final legs = <List<Place>>[];
    for (final leg in route['legs'] as List) {
      final road = <Place>[];
      for (final step in (leg as Map)['steps'] as List) {
        for (final pair in ((step as Map)['geometry'] as Map)['coordinates']) {
          final next = place(pair);
          // Each step begins where the one before ended.
          if (road.isEmpty || road.last != next) road.add(next);
        }
      }
      // Two points in one spot still make a stretch.
      if (road.length == 1) road.add(road.first);
      if (road.isEmpty) throw noRoad;
      legs.add(road);
    }
    return (
      legs: legs,
      stops: [
        for (final point in answer['waypoints'] as List)
          place((point as Map)['location']),
      ],
    );
  } on RoadException {
    rethrow;
  } catch (error) {
    debugPrint('The road answer could not be read: $error');
    throw noService;
  }
}

/// The finder that asks the server, leaving a second between two questions and
/// remembering the answers, so that taking a change back asks nothing.
RoadFinder osrmRoads({http.Client? client}) {
  final asker = client ?? http.Client();
  final known = <Uri, Road>{};
  var free = DateTime.fromMillisecondsSinceEpoch(0);
  return (places) async {
    final uri = roadUri(places);
    final before = known[uri];
    if (before != null) return before;

    final wait = free.difference(DateTime.now());
    free = DateTime.now().add(
      (wait.isNegative ? Duration.zero : wait) + const Duration(seconds: 1),
    );
    if (!wait.isNegative) await Future<void>.delayed(wait);

    final http.Response answer;
    try {
      answer = await asker
          .get(uri, headers: appHeaders)
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      debugPrint('Asking for the road failed: $error');
      throw noService;
    }
    // A place with no road near it is answered with an error and a reason.
    if (answer.statusCode != 200 && answer.statusCode != 400) throw noService;
    return known[uri] = parseRoad(answer.body);
  };
}
