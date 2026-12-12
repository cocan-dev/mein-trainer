/// Colors that show how hard the riding is.
library;

import 'package:material_ui/material_ui.dart';

/// A range of power relative to FTP, the usual way cyclists describe effort.
class PowerZone {
  const PowerZone(this.number, this.name, this.upTo, this.color, this.back);

  final int number;
  final String name;

  /// Highest share of FTP still in this zone.
  final double upTo;

  /// For the zone bar, and a darker one to put numbers on.
  final Color color;
  final Color back;
}

const powerZones = [
  PowerZone(1, 'recovery', 0.55, Color(0xff8ba0aa), Color(0xff232c30)),
  PowerZone(2, 'endurance', 0.75, Color(0xff6fd08a), Color(0xff1d3a26)),
  PowerZone(3, 'tempo', 0.90, Color(0xffd9c65a), Color(0xff3a3519)),
  PowerZone(4, 'threshold', 1.05, Color(0xffe2914a), Color(0xff40291a)),
  PowerZone(5, 'hard', double.infinity, Color(0xffdd5f55), Color(0xff421f1d)),
];

PowerZone powerZone(int watts, int ftp) =>
    powerZones.firstWhere((zone) => watts <= zone.upTo * ftp);

Color slopeColor(double percent) => switch (percent) {
  < 0 => const Color(0xff6fb4f0),
  < 3 => const Color(0xff86d6c8),
  < 6 => const Color(0xffb7d46a),
  < 10 => const Color(0xfff0a04b),
  _ => const Color(0xfff0665c),
};
