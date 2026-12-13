import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/famous_climbs.dart';

void main() {
  testWidgets('the famous climbs that come with the app are all real climbs', (
    tester,
  ) async {
    final climbs = await loadFamousClimbs();

    // Kilometres and metres climbed as usually given for each.
    const known = {
      'alpe-dhuez': (13.8, 1100),
      'mont-ventoux': (21.4, 1600),
      'tourmalet': (19.0, 1400),
      'galibier': (18.1, 1250),
      'stelvio': (24.3, 1840),
      'mortirolo': (12.4, 1300),
      'angliru': (12.5, 1250),
      'sa-calobra': (9.5, 670),
      'transfagarasan': (30.0, 1500),
    };
    expect(climbs.map((c) => c.id), known.keys);
    for (final climb in climbs) {
      final (km, gain) = known[climb.id]!;
      final track = climb.track;
      final rise = track.elevation(track.length) - track.elevation(0);
      expect(track.length / 1000, closeTo(km, km * 0.1), reason: climb.id);
      expect(rise, closeTo(gain, gain * 0.1), reason: climb.id);
      for (var s = 0.0; s < track.length; s += 100) {
        final grade = (track.elevation(s + 100) - track.elevation(s));
        expect(grade, inInclusiveRange(-3, 22), reason: '${climb.id} at $s m');
      }
    }
  });
}
