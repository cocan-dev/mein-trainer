/// Reading the track out of a GPX file.
library;

/// One place on a route: where it is, and how high in metres.
typedef RoutePoint = ({double lat, double lon, double ele});

final _point = RegExp(r'<trkpt\b([^>]*)>(.*?)</trkpt>', dotAll: true);
final _lat = RegExp(r'\blat\s*=\s*"([^"]*)"');
final _lon = RegExp(r'\blon\s*=\s*"([^"]*)"');
final _ele = RegExp(r'<ele>\s*([^<\s]+)\s*</ele>');

/// The points of the track in [gpx], in order. Throws a [FormatException] when
/// there is no track with heights to ride.
List<RoutePoint> parseGpx(String gpx) {
  final points = <RoutePoint>[];
  for (final match in _point.allMatches(gpx)) {
    double? number(RegExp pattern, int group) =>
        double.tryParse(pattern.firstMatch(match[group]!)?[1] ?? '');
    final lat = number(_lat, 1);
    final lon = number(_lon, 1);
    final ele = number(_ele, 2);
    if (lat == null || lon == null || ele == null) continue;
    points.add((lat: lat, lon: lon, ele: ele));
  }
  if (points.length < 2) {
    throw const FormatException('No track with heights in this GPX file.');
  }
  return points;
}
