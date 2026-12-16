import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/ftms/ftms.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/ui/rider_art.dart';
import 'package:mein_trainer/weather/weather.dart';

import 'app_test.dart' show app;
import 'fake_trainer.dart';
import 'memory_route_store.dart';
import 'memory_settings.dart';
import 'road.dart';

/// Two kilometres at 5 %.
final _climb = RouteTrack(
  spacing: 1000,
  elevations: [0, 50, 100],
  headings: [0, 0, 0],
);

void main() {
  test('there are four women and four men to choose from', () {
    expect(riderLooks.where((r) => r.woman), hasLength(4));
    expect(riderLooks.where((r) => !r.woman), hasLength(4));
    expect({for (final r in riderLooks) r.id}, hasLength(8));
    for (final rival in RouteRide(_climb).rivals) {
      expect(riderLook(rival.look).id, rival.look);
    }
  });

  test('more power is faster, a steeper road slower', () {
    final flat = speedFor(200, 0, 84);

    expect(flat * 3.6, inInclusiveRange(30, 37));
    expect(speedFor(300, 0, 84), greaterThan(flat));
    expect(speedFor(200, 8, 84) * 3.6, inInclusiveRange(9, 12));
  });

  test('a ride keeps the time to each hundred metres', () {
    final ride = RouteRide(_climb);
    for (var i = 0; i < 60; i++) {
      ride.advance(10, 2);
    }

    expect(ride.distance, 600);
    expect(ride.splits, [20, 40, 60, 80, 100, 120]);
    expect(ride.newBest, ride.splits);
  });

  test('the best ride is chased, and only beaten by a faster one', () {
    final best = [for (var i = 1; i <= 6; i++) i * 20.0];
    final slower = RouteRide(_climb, best: best);
    for (var i = 0; i < 70; i++) {
      slower.advance(10, 2.5);
    }

    expect(slower.behind, isNull, reason: 'past where the best one got');
    expect(slower.ghost, 600);
    expect(slower.newBest, isNull);

    final faster = RouteRide(_climb, best: best);
    for (var i = 0; i < 25; i++) {
      faster.advance(10, 1.5);
    }
    expect(faster.behind, closeTo(-12.5, 0.01));
    expect(faster.ghost, closeTo(187.5, 0.01));
    for (var i = 0; i < 40; i++) {
      faster.advance(10, 1.5);
    }
    expect(faster.newBest, faster.splits);
  });

  test('a ride begun part of the way up is not compared', () {
    final ride = RouteRide(_climb, startAt: 500, best: const [20, 40]);
    ride.advance(600, 100);

    expect(ride.ghost, isNull);
    expect(ride.behind, isNull);
    expect(ride.newBest, isNull);
  });

  test('riders are passed, and the top is reached', () {
    final ride = RouteRide(_climb, ftp: 200);

    expect(ride.next!.name, 'Lea');
    expect(ride.advance(60, 6), 'You passed Lea!');
    expect(ride.next!.name, 'Tom');
    expect(ride.advance(5000, 500), 'You made it to the top!');
    expect(ride.distance, 2000);
    expect(ride.finished, isTrue);
    expect(ride.advance(10, 1), isNull);
  });

  testWidgets('pick a rider, ride the climb and set the trainer to it', (
    tester,
  ) async {
    final device = tester.platformDispatcher;
    device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(device.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var time = DateTime(2026, 12, 13, 10);
    final fake = FakeTrainer();
    final settings = MemorySettings();
    final routes = MemoryRouteStore();
    // Fourteen kilometres: gentle, then steep, then in between.
    await routes.add((
      id: 'own-1',
      name: 'Test hill',
      gpx: road([(2000, 2), (2000, 11), (10000, 6)]),
    ));
    await tester.pumpWidget(
      app(fake, settings: settings, routes: routes, now: () => time),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your rider'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('w-sprinter')));
    await tester.pumpAndSettle();
    expect(settings.rider, isA<RiderChoice>());
    expect(settings.rider!.look, 'w-sprinter');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Test hill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start ride'));
    await tester.pumpAndSettle();

    expect(find.text('14.0 km'), findsOneWidget);
    expect(fake.sentGrades.last, 2);

    // Four minutes at 36 km/h is 2.4 km, where the road is at 11 %.
    for (var i = 0; i < 241; i++) {
      time = time.add(const Duration(seconds: 1));
      fake.ride(kmh: 36, rpm: 90, watts: 250);
      await tester.pump();
    }
    await tester.pumpAndSettle(const Duration(seconds: 4));

    expect(find.text('11.6 km'), findsOneWidget);
    expect(fake.sentGrades.last, 11);
    expect(find.byTooltip('Steeper'), findsNothing);

    await tester.tap(find.byTooltip('End ride'));
    await tester.pumpAndSettle();
    // Saved, so these times become the ride to chase.
    expect(settings.bests, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Save ride'));
    await tester.pumpAndSettle();

    expect(fake.connected, isFalse);
    expect(settings.bests['own-1'], hasLength(greaterThan(20)));
  });

  testWidgets('the wind on a route is shown, felt and switched off', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeTrainer();
    final routes = MemoryRouteStore();
    // Due north, so a north wind is met head on.
    await routes.add((id: 'own-1', name: 'North', gpx: road([(3000, 2)])));
    final asked = <(double, double)>[];
    await tester.pumpWidget(
      app(
        fake,
        routes: routes,
        weather: (lat, lon) async {
          asked.add((lat, lon));
          return const Weather(
            temperature: 9.4,
            windKmh: 30,
            windFrom: 0,
            sky: Sky.rain,
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('North'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start ride'));
    await tester.pumpAndSettle();

    /// The wind of the last slope sent, in m/s.
    double wind() =>
        ByteData.sublistView(
          fake.written.lastWhere((c) => c.first == Command.simulationOp),
        ).getInt16(1, Endian.little) /
        1000;

    expect(asked, [(45.0, 6.0)]);
    expect(find.text('Headwind'), findsOneWidget);
    expect(find.text('30 km/h · 9° · rain'), findsOneWidget);
    // Six tenths of the forecast wind reaches the rider.
    expect(wind(), 5);

    await tester.tap(find.text('Headwind'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Weather off'), findsOneWidget);
    expect(wind(), 0);

    await tester.tap(find.textContaining('Weather off'));
    await tester.pumpAndSettle();
    expect(wind(), 5);
  });

  testWidgets('a famous route is shown first and then ridden', (tester) async {
    final device = tester.platformDispatcher;
    device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(device.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeTrainer();
    await tester.pumpWidget(app(fake));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mont Ventoux from Bédoin'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Mont Ventoux from Bédoin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mont Ventoux from Bédoin'));
    await tester.pumpAndSettle();
    expect(find.textContaining('for you'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsNothing);
    await tester.tap(find.text('Start ride'));
    await tester.pumpAndSettle();

    expect(find.textContaining(' km'), findsWidgets);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(360, 640), Size(800, 360), Size(1024, 1366)]) {
    testWidgets('the route ride fits $size', (tester) async {
      final device = tester.platformDispatcher;
      device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(device.clearAccessibilityFeaturesTestValue);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          FakeTrainer(),
          weather: (_, _) async => const Weather(
            temperature: 15,
            windKmh: 38,
            windFrom: 90,
            sky: Sky.thunder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Your rider'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Routes'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Mont Ventoux from Bédoin'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(find.text('Mont Ventoux from Bédoin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mont Ventoux from Bédoin'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Start ride'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start ride'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Pause'), findsOneWidget);
    });
  }
}
