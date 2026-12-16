import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/heart_rate/heart_rate_monitor.dart';
import 'package:mein_trainer/routes/race.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/ui/route_view.dart';

import 'app_test.dart' show app;
import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_route_store.dart';
import 'memory_settings.dart';
import 'road.dart';

class _ListeningTv extends TvLink {
  _ListeningTv()
    : super(
        remembered: () async => null,
        remember: (_) async {},
        identity: () async => (key: '', name: ''),
        isPaired: (_) async => false,
        paired: (_) async {},
      );

  final heard = <TvRideNow>[];

  @override
  void update(TvRideNow now) => heard.add(now);
}

void main() {
  void still(WidgetTester tester) {
    final device = tester.platformDispatcher;
    device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(device.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('a route is raced by the rules that are picked', (tester) async {
    still(tester);
    final routes = MemoryRouteStore();
    await routes.add((id: 'own-1', name: 'Flat', gpx: road([(9000, 0)])));
    await tester.pumpWidget(app(FakeTrainer(), routes: routes));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flat'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Race'));
    await tester.pumpAndSettle();
    expect(find.text('Race on Flat'), findsOneWidget);
    await tester.tap(find.text('Olympic'));
    await tester.tap(find.text('Start race'));
    await tester.pumpAndSettle();

    expect(find.textContaining('00:00 race'), findsOneWidget);
    expect(find.text('of 24'), findsOneWidget);
    expect(find.text('9.0 km'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drafting too long is a card, a stop in the box and a result', (
    tester,
  ) async {
    still(tester);
    var time = DateTime(2026, 12, 16, 10);
    final fake = FakeTrainer();
    final trainer = TrainerController(fake, now: () => time);
    await trainer.connect('trainer');
    final track = RouteTrack(
      spacing: 1000,
      elevations: [0, 0, 0, 0],
      headings: [0, 0, 0, 0],
    );
    final lea = Rival('Lea', 'w-sprinter', 0, 143, 9);
    final store = MemoryRideStore();
    final tv = _ListeningTv();
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => TvScope(link: tv, child: child!),
        home: RouteRideScreen(
          route: NamedRoute('flat', 'Flat', track),
          trainer: trainer,
          heartRate: HeartRateMonitor(fake),
          store: store,
          exporter: FakeExporter(),
          settings: MemorySettings(),
          keepAwake: (_) async {},
          race: RaceRules.sprint,
          buildRace: (rules) =>
              Race(track, rules, rivals: [lea], boxes: const [800]),
        ),
      ),
    );
    await tester.pump();

    Future<void> ride(int seconds, {double kmh = 30}) async {
      for (var i = 0; i < seconds; i++) {
        time = time.add(const Duration(seconds: 1));
        fake.ride(kmh: kmh, rpm: 90, watts: 200);
        await tester.pump(const Duration(seconds: 1));
      }
    }

    await ride(12);
    expect(find.text('Drafting · pass Lea'), findsOneWidget);
    expect(find.text('2nd'), findsOneWidget);

    await ride(17);
    expect(find.text('Blue card: drafting'), findsOneWidget);
    expect(find.textContaining('at the box in'), findsOneWidget);

    // Off the wheel, and on to the box.
    lea.distance += 400;
    await ride(75);
    expect(find.text('Penalty box'), findsOneWidget);
    expect(find.text('Keep your legs turning'), findsOneWidget);

    await ride(35, kmh: 12);
    expect(find.text('Penalty box'), findsNothing);

    await ride(95, kmh: 130);
    expect(find.text('Race finished'), findsOneWidget);
    expect(find.text('Riding time'), findsOneWidget);
    expect(find.textContaining('Drafting, km 0.'), findsOneWidget);
    expect(find.text('Race time'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await trainer.disconnect();
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the draft zone lies still behind a rider at the same pace', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var time = DateTime(2026, 12, 16, 10);
    final fake = FakeTrainer();
    final trainer = TrainerController(fake, now: () => time);
    await trainer.connect('trainer');
    final track = RouteTrack(
      spacing: 1000,
      elevations: [0, 0, 0, 0],
      headings: [0, 0, 0, 0],
    );
    const kmh = 30.0;
    // What it takes to hold that pace on the flat.
    const v = kmh / 3.6;
    final lea = Rival(
      'Lea',
      'w-sprinter',
      0,
      v * 84 * 9.81 * 0.004 + 0.2 * v * v * v,
      8,
    );
    final tv = _ListeningTv();
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => TvScope(link: tv, child: child!),
        home: RouteRideScreen(
          route: NamedRoute('flat', 'Flat', track),
          trainer: trainer,
          heartRate: HeartRateMonitor(fake),
          store: MemoryRideStore(),
          exporter: FakeExporter(),
          settings: MemorySettings(),
          keepAwake: (_) async {},
          race: RaceRules.half,
          buildRace: (rules) => Race(track, rules, rivals: [lea]),
        ),
      ),
    );
    await tester.pump();

    RideMotion motion() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<RouteViewPainter>()
        .single
        .motion;

    // Sixty pictures a second, and a word from the trainer twice a second, as
    // unevenly as Bluetooth brings them.
    var next = 0;
    var word = 0;
    final gaps = <double>[];
    for (var frame = 0; frame < 16 * 60; frame++) {
      time = time.add(const Duration(milliseconds: 16));
      if (frame == next) {
        fake.ride(kmh: kmh, rpm: 90, watts: 150);
        next += const [27, 36, 31, 24, 38][word++ % 5];
      }
      await tester.pump(const Duration(milliseconds: 16));
      final zone = motion().zone;
      if (frame == 6 * 60) tv.heard.clear();
      if (frame > 6 * 60 && zone != null) {
        gaps.add(zone.of.distance - motion().distance);
      }
    }

    var jump = 0.0;
    for (var i = 1; i < gaps.length; i++) {
      final by = (gaps[i] - gaps[i - 1]).abs();
      if (by > jump) jump = by;
    }
    gaps.sort();
    final swing = gaps.last - gaps.first;
    printOnFailure(
      'swing ${swing.toStringAsFixed(2)} m, '
      'worst jump ${(jump * 100).toStringAsFixed(1)} cm a picture',
    );
    expect(gaps.length, greaterThan(500));
    expect(swing, lessThan(0.6));
    expect(jump, lessThan(0.03));

    // The TV is told the same gap, not one that comes and goes.
    final told = [
      for (final now in tv.heard) now.others.single.distance - now.distance,
    ]..sort();
    expect(told.length, greaterThan(20));
    expect(told.last - told.first, lessThan(0.6));

    await tester.pumpWidget(const SizedBox());
    await trainer.disconnect();
    await tester.pump(const Duration(seconds: 10));
  });
}
