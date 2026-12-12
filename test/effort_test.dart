import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/effort.dart';

void main() {
  test('sorts power into zones relative to FTP', () {
    final zones = [
      for (final watts in [0, 110, 111, 150, 180, 210, 211, 900])
        powerZone(watts, 200).number,
    ];

    expect(zones, [1, 1, 2, 2, 3, 4, 5, 5]);
  });

  test('places power on a gauge with equal room for every zone', () {
    expect(gaugePosition(0, 200), 0);
    expect(gaugePosition(110, 200), closeTo(0.2, 0.001)); // end of zone 1
    expect(gaugePosition(130, 200), closeTo(0.3, 0.001)); // middle of zone 2
    expect(gaugePosition(900, 200), 1);
  });
}
