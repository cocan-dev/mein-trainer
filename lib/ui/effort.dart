/// Colors that show how hard the riding is.
library;

import 'package:material_ui/material_ui.dart';

/// A range of power relative to FTP, the usual way cyclists describe effort.
class PowerZone {
  const PowerZone(this.number, this.name, this.upTo, this.color);

  final int number;
  final String name;

  /// Highest share of FTP still in this zone.
  final double upTo;
  final Color color;
}

const powerZones = [
  PowerZone(1, 'recovery', 0.55, Color(0xff8ba0aa)),
  PowerZone(2, 'endurance', 0.75, Color(0xff53e08a)),
  PowerZone(3, 'tempo', 0.90, Color(0xffe8d45c)),
  PowerZone(4, 'threshold', 1.05, Color(0xfff09a45)),
  PowerZone(5, 'hard', double.infinity, Color(0xffff5a50)),
];

PowerZone powerZone(int watts, int ftp) =>
    powerZones.firstWhere((zone) => watts <= zone.upTo * ftp);

/// Where the power sits on a gauge that gives every zone the same room,
/// from 0 to 1.
double gaugePosition(int watts, int ftp) {
  final zone = powerZone(watts, ftp);
  final from = zone.number == 1 ? 0.0 : powerZones[zone.number - 2].upTo;
  // The hardest zone has no end; the gauge is full at 160 % of FTP.
  final to = zone.upTo.isFinite ? zone.upTo : 1.6;
  final within = ((watts / ftp - from) / (to - from)).clamp(0.0, 1.0);
  return (zone.number - 1 + within) / powerZones.length;
}

Color slopeColor(double percent) => switch (percent) {
  < 0 => const Color(0xff6fb4f0),
  < 3 => const Color(0xff86d6c8),
  < 6 => const Color(0xffb7d46a),
  < 10 => const Color(0xfff0a04b),
  _ => const Color(0xfff0665c),
};

/// The colors of a route: along the edges of the road, the map and the
/// profile. Always shown with the figure, never alone.
// Rounded first: a 9 % stretch works out as 8.999999.
Color gradeColor(double percent) => switch ((percent * 10).round() / 10) {
  >= 11 => const Color(0xffc9342b),
  >= 9 => const Color(0xfff0622f),
  >= 6 => const Color(0xfff59a3c),
  _ => const Color(0xfff5d042),
};

/// A range of heart rate relative to the maximum.
class HeartZone {
  const HeartZone(this.number, this.name, this.color);

  final int number;
  final String name;
  final Color color;
}

const heartZones = [
  HeartZone(1, 'very easy', Color(0xff8ba0aa)),
  HeartZone(2, 'easy', Color(0xff6fb4f0)),
  HeartZone(3, 'moderate', Color(0xff53e08a)),
  HeartZone(4, 'hard', Color(0xfff09a45)),
  HeartZone(5, 'maximum', Color(0xffff5a50)),
];

/// In the usual steps of a tenth of the maximum, from 60 % up.
HeartZone heartZone(int bpm, int maxHeartRate) =>
    heartZones[((bpm * 10 / maxHeartRate).floor() - 5).clamp(0, 4)];
