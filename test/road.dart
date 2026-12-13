/// A GPX file of a straight road north, for tests.
library;

/// [stretches] are lengths in metres and their slopes in percent.
String road(List<(double, double)> stretches, {String? name}) {
  const step = 20.0;
  final points = StringBuffer();
  var north = 0.0, height = 500.0;
  void add() => points.write(
    '<trkpt lat="${45 + north / 110540}" lon="6"><ele>$height</ele></trkpt>',
  );
  add();
  for (final (length, grade) in stretches) {
    for (var done = 0.0; done < length; done += step) {
      north += step;
      height += step * grade / 100;
      add();
    }
  }
  final title = name == null ? '' : '<name>$name</name>';
  return '<gpx><trk>$title<trkseg>$points</trkseg></trk></gpx>';
}
