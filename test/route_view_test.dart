import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/ui/ride_art.dart';
import 'package:mein_trainer/ui/rider_art.dart';
import 'package:mein_trainer/ui/route_view.dart';

import '../tool/frame_stats.dart';
import '../tool/speed_test.dart';

void main() {
  test('the track gives height, slope and what is left to climb', () {
    final track = RouteTrack(
      spacing: 100,
      elevations: [0, 10, 5, 15],
      headings: [0, 0, 0, 0],
    );

    expect(track.length, 300);
    expect(track.elevation(50), 5);
    expect(track.elevation(1000), 15);
    expect(track.grade(20), closeTo(10, 0.001));
    expect(track.grade(120), closeTo(-5, 0.001));
    expect(track.ascentLeft(0), 20);
    expect(track.ascentLeft(200), 10);
    expect(track.north.last, closeTo(300, 0.001));
  });

  test('the demo climb has hairpins', () {
    final track = RouteTrack.demoClimb();

    expect(track.length, 14000);
    expect(track.bends.length, greaterThan(15));
  });

  test('frame figures count the late ones', () {
    final stats = FrameStats();
    for (var i = 0; i < 99; i++) {
      stats.add(
        const Duration(milliseconds: 2),
        const Duration(milliseconds: 4),
        budget: 8,
      );
    }
    stats.add(
      const Duration(milliseconds: 2),
      const Duration(milliseconds: 20),
      budget: 8,
    );

    expect(stats.late, 1);
    expect(stats.latePercent, 1);
    expect(stats.build, 2);
    expect(stats.rasterSlow, 4);
  });

  testWidgets('every rider draws all along the route', (tester) async {
    final track = RouteTrack.demoClimb();
    final motion = RideMotion()
      ..others.add(OtherRider('m-classic', const Color(0xffffffff), 1, 'Sam'));
    final art = RideArt();
    addTearDown(motion.dispose);
    addTearDown(art.dispose);

    var at = 0.0;
    for (final look in riderLooks) {
      await tester.pumpWidget(
        CustomPaint(
          size: const Size(400, 700),
          painter: RouteViewPainter(
            track: track,
            motion: motion,
            art: art,
            rider: look.id,
            jersey: Color(look.jersey),
            scenery: 4,
          ),
        ),
      );
      for (var step = 0; step < 8; step++) {
        motion.others.single.distance = at + 30;
        motion.move(distance: at, pedals: at / 7, clock: at, speed: 24);
        await tester.pump();
        at = (at + 230) % track.length;
      }
    }
    motion.move(distance: track.length, pedals: 0);
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('road markings slide without jumping', (tester) async {
    final track = RouteTrack(
      spacing: 100,
      elevations: [0, 0, 0, 0, 0],
      headings: [0, 0, 0, 0, 0],
    );
    final motion = RideMotion();
    addTearDown(motion.dispose);
    final art = RideArt();
    addTearDown(art.dispose);
    final painter = RouteViewPainter(
      track: track,
      motion: motion,
      art: art,
      rider: 'm-climber',
      jersey: const Color(0xff2f6fd8),
    );
    const size = Size(400, 800);

    // Where the middle line starts and stops, under the rider's wheel.
    Future<List<int>> edges(double distance) async {
      motion.move(distance: distance, pedals: 0);
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), size);
      final image = await recorder.endRecording().toImage(400, 800);
      final pixels = (await image.toByteData())!;
      image.dispose();
      // The eye is over the right lane, so the middle line runs off to the
      // left as it comes nearer.
      int column(int row) => (200 - 0.9375 * (row - 288) / 2.4).round();
      bool white(int row) =>
          pixels.getUint8((row * 400 + column(row)) * 4) > 200;
      return [
        for (var row = 561; row < 800; row++)
          if (white(row) != white(row - 1)) row,
      ];
    }

    await tester.runAsync(() async {
      var before = await edges(100);
      var seen = 0;
      // Two centimetres at a time, over one dash and one gap.
      for (var step = 1; step <= 400; step++) {
        final now = await edges(100 + step * 0.02);
        for (final row in before.where((row) => row < 790)) {
          seen++;
          expect(
            now.any((next) => next >= row - 1 && next <= row + 6),
            isTrue,
            reason: 'edge at row $row is gone after step $step: $now',
          );
        }
        before = now;
      }
      expect(seen, greaterThan(100));
    });
  });

  for (final (name, percent, open) in [
    ('a valley opens below a descent', -8.0, true),
    ('a flat road has no valley', 0.0, false),
    ('a climb has no valley', 8.0, false),
  ]) {
    testWidgets(name, (tester) async {
      final track = RouteTrack(
        spacing: 100,
        elevations: [for (var i = 0; i <= 30; i++) 1000 + i * percent],
        headings: List.filled(31, 0),
      );
      final motion = RideMotion()..move(distance: 1000, pedals: 0);
      addTearDown(motion.dispose);
      final art = RideArt();
      addTearDown(art.dispose);
      final painter = RouteViewPainter(
        track: track,
        motion: motion,
        art: art,
        rider: 'm-climber',
        jersey: const Color(0xff2f6fd8),
      );

      final fields = await tester.runAsync(() async {
        final recorder = PictureRecorder();
        painter.paint(Canvas(recorder), const Size(400, 800));
        final image = await recorder.endRecording().toImage(400, 800);
        final pixels = (await image.toByteData())!;
        image.dispose();
        var count = 0;
        for (var i = 0; i < 400 * 800; i++) {
          // The fields far below, which are drawn nowhere else.
          if (pixels.getUint32(i * 4) == 0x789c70ff) count++;
        }
        return count;
      });

      expect(fields, open ? greaterThan(1000) : 0);
    });
  }

  for (final (name, size) in [
    ('upright', const Size(360, 700)),
    ('on its side', const Size(915, 412)),
  ]) {
    testWidgets('the speed test fits a phone $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: SpeedTestScreen()));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Scenery x1'));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Scenery x4'), findsOneWidget);
      expect(find.textContaining('to climb'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
