/// Reading the track out of a GPX file.
library;

/// One place on a route: where it is, and how high in metres.
typedef RoutePoint = ({double lat, double lon, double ele});

// Recorded tracks use trkpt, planned routes rtept. A point may close itself.
final _point = RegExp(
  r'<(trkpt|rtept)\b([^>]*?)(?:/>|>(.*?)</\1>)',
  dotAll: true,
);
final _lat = RegExp('\\blat\\s*=\\s*["\']([^"\']*)["\']');
final _lon = RegExp('\\blon\\s*=\\s*["\']([^"\']*)["\']');
final _ele = RegExp(r'<ele>\s*([^<\s]+)\s*</ele>');
final _trackName = RegExp(
  r'<(?:trk|rte)\b[^>]*>\s*<name>(.*?)</name>',
  dotAll: true,
);
final _fileName = RegExp(
  r'<metadata\b[^>]*>\s*<name>(.*?)</name>',
  dotAll: true,
);

/// The points of the track in [gpx], in order. Throws a [FormatException], in
/// words for the rider, when there is no track with heights to ride.
List<RoutePoint> parseGpx(String gpx) {
  final points = <RoutePoint>[];
  var places = 0;
  for (final match in _point.allMatches(gpx)) {
    double? number(RegExp pattern, String? text) =>
        double.tryParse(pattern.firstMatch(text ?? '')?[1] ?? '');
    final lat = number(_lat, match[2]);
    final lon = number(_lon, match[2]);
    if (lat == null || lon == null) continue;
    places++;
    final ele = number(_ele, match[3]);
    if (ele == null) continue;
    points.add((lat: lat, lon: lon, ele: ele));
  }
  if (places < 2) {
    throw const FormatException('This is not a GPX file with a route in it.');
  }
  if (points.length < 2) {
    throw const FormatException(
      'This file has no heights, so there are no slopes to ride.',
    );
  }
  return points;
}

/// What [gpx] calls its route, if it says.
String? gpxName(String gpx) {
  final match = _trackName.firstMatch(gpx) ?? _fileName.firstMatch(gpx);
  if (match == null) return null;
  final name = match[1]!
      .replaceAll('<![CDATA[', '')
      .replaceAll(']]>', '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return name.isEmpty ? null : name;
}
