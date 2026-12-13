/// How high places are, from Open-Meteo.com: the Copernicus 90 m height model,
/// on the same terms as the weather.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'road_finder.dart';

/// The height of each place in metres. Throws when they cannot be had.
typedef HeightFinder = Future<List<double>> Function(List<Place> places);

/// The most places the service takes in one question.
const _most = 100;

Uri heightsUri(List<Place> places) =>
    Uri.https('api.open-meteo.com', '/v1/elevation', {
      'latitude': places.map((p) => p.lat.toStringAsFixed(4)).join(','),
      'longitude': places.map((p) => p.lon.toStringAsFixed(4)).join(','),
    });

/// The finder that asks the service, only about places it has not heard of.
HeightFinder openMeteoHeights({http.Client? client}) {
  final asker = client ?? http.Client();
  final known = <Place, double>{};
  return (places) async {
    final wanted = places.where((p) => !known.containsKey(p)).toSet().toList();
    for (var from = 0; from < wanted.length; from += _most) {
      final some = wanted.sublist(from, min(from + _most, wanted.length));
      final answer = await asker
          .get(heightsUri(some), headers: appHeaders)
          .timeout(const Duration(seconds: 15));
      if (answer.statusCode != 200) {
        throw http.ClientException('Heights: ${answer.statusCode}');
      }
      final heights = (jsonDecode(answer.body)['elevation'] as List)
          .cast<num>();
      for (var i = 0; i < some.length; i++) {
        known[some[i]] = heights[i].toDouble();
      }
    }
    return [for (final place in places) known[place]!];
  };
}

/// For the tests of this file.
@visibleForTesting
const mostPlacesAsked = _most;
