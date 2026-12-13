/// A drawn route kept as a GPX file: the road to ride as its track, and the
/// tapped points as waypoints, so that it can be opened and changed again.
library;

import '../routes/gpx.dart';
import 'road_finder.dart';

const _made = 'creator="Mein Trainer"';

final _waypoint = RegExp(
  r'<wpt lat="([^"]+)" lon="([^"]+)"><type>via</type></wpt>',
);

String _escaped(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String drawnGpx(String name, List<Place> points, List<RoutePoint> line) {
  String at(double lat, double lon) =>
      'lat="${lat.toStringAsFixed(6)}" lon="${lon.toStringAsFixed(6)}"';
  final gpx = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<gpx version="1.1" $_made '
    'xmlns="http://www.topografix.com/GPX/1/1">\n',
  );
  for (final point in points) {
    gpx.writeln('<wpt ${at(point.lat, point.lon)}><type>via</type></wpt>');
  }
  gpx.writeln('<trk><name>${_escaped(name)}</name><trkseg>');
  for (final point in line) {
    gpx.writeln(
      '<trkpt ${at(point.lat, point.lon)}>'
      '<ele>${point.ele.toStringAsFixed(1)}</ele></trkpt>',
    );
  }
  gpx.writeln('</trkseg></trk>\n</gpx>');
  return gpx.toString();
}

/// The points [gpx] was drawn through; null when it was not drawn here.
List<Place>? drawnPoints(String gpx) {
  if (!gpx.contains(_made)) return null;
  final points = [
    for (final match in _waypoint.allMatches(gpx))
      (lat: double.parse(match[1]!), lon: double.parse(match[2]!)),
  ];
  return points.length < 2 ? null : points;
}
