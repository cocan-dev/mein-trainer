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
}
