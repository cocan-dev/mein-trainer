/// Looking up a town by its name, with Open-Meteo.com and its GeoNames data.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'road_finder.dart';

/// A town or other named place.
typedef NamedPlace = ({String name, String about, Place place});

/// The places called [name], the best first. Throws when it cannot ask.
typedef PlaceSearch = Future<List<NamedPlace>> Function(String name);

Uri placeUri(String name) => Uri.https(
  'geocoding-api.open-meteo.com',
  '/v1/search',
  {'name': name, 'count': '8', 'language': 'en'},
);

List<NamedPlace> parsePlaces(String body) {
  final found = jsonDecode(body)['results'] as List? ?? const [];
  return [
    for (final place in found.cast<Map<String, dynamic>>())
      (
        name: place['name'] as String,
        about: [
          place['admin1'],
          place['country'],
        ].whereType<String>().join(', '),
        place: (
          lat: (place['latitude'] as num).toDouble(),
          lon: (place['longitude'] as num).toDouble(),
        ),
      ),
  ];
}

Future<List<NamedPlace>> openMeteoPlaces(String name) async {
  final answer = await http
      .get(placeUri(name), headers: appHeaders)
      .timeout(const Duration(seconds: 10));
  if (answer.statusCode != 200) {
    throw http.ClientException('Search: ${answer.statusCode}');
  }
  return parsePlaces(utf8.decode(answer.bodyBytes));
}
