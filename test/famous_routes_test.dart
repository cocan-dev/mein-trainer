import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/famous_routes.dart';
import 'package:mein_trainer/routes/route_ride.dart';

void main() {
  testWidgets('there are three lengths of each level', (tester) async {
    final routes = await loadFamousRoutes();

    for (final level in RouteLevel.values) {
      final lengths = [
        for (final r in routes)
          if (r.level == level) r.about,
      ];
      expect(lengths, hasLength(3));
      expect(lengths, orderedEquals([...lengths]..sort()));
    }
    // The files that are in the app are the roads they say.
    for (final r in routes) {
      final track = r.route?.track;
      if (track == null) continue;
      expect(
        track.length / 1000,
        closeTo(r.about, r.about * 0.1),
        reason: r.id,
      );
      expect(levelOf(track), r.level, reason: r.id);
    }
  });

  testWidgets('Mont Ventoux is as high as the real one', (tester) async {
    final routes = await loadFamousRoutes();
    final track = routes
        .singleWhere((r) => r.id == 'mont-ventoux')
        .route!
        .track;

    final rise = track.elevation(track.length) - track.elevation(0);
    expect(rise, closeTo(1600, 160));
    for (var s = 0.0; s < track.length; s += 100) {
      final grade = track.elevation(s + 100) - track.elevation(s);
      expect(grade, inInclusiveRange(-3, 22), reason: 'at $s m');
    }
  });
}
