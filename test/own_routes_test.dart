import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/gpx.dart';
import 'package:mein_trainer/routes/own_routes.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/ui/routes_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'app_test.dart' show app;
import 'fake_trainer.dart';
import 'memory_route_store.dart';
import 'road.dart';

void main() {
  test('a route is named by its file, or else after the file', () async {
    final store = MemoryRouteStore();
    final now = DateTime(2026, 12, 13);

    final named = await addRoute(
      store,
      'a.gpx',
      utf8.encode(road([(1000, 2)], name: 'Home &amp; back')),
      now,
    );
    expect(named.name, 'Home & back');

    final unnamed = await addRoute(
      store,
      'Sunday.GPX',
      utf8.encode(road([(1000, 2)])),
      now.add(const Duration(seconds: 1)),
    );
    expect(unnamed.name, 'Sunday');
    expect((await store.list()).map((r) => r.name), ['Sunday', 'Home & back']);
  });

  test('planned routes and self-closed points are read too', () {
    const gpx =
        '<gpx><rte><rtept lat="1" lon="2"><ele>3</ele></rtept>'
        "<rtept lon='2.1' lat='1'><ele>4</ele></rtept></rte></gpx>";
    expect(parseGpx(gpx), hasLength(2));
    expect(
      () => parseGpx(
        '<trkpt lat="1" lon="2"/><trkpt lat="1" lon="3"><ele>4</ele></trkpt>',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('a file that cannot be ridden is not kept, and says why', () async {
    final store = MemoryRouteStore();
    for (final (text, why) in [
      ('not a route', 'not a GPX file'),
      ('<trkpt lat="1" lon="2"/><trkpt lat="1" lon="3"/>', 'no heights'),
      (road([(100, 2)]), 'too short'),
    ]) {
      await expectLater(
        addRoute(store, 'x.gpx', utf8.encode(text), DateTime(2026)),
        throwsA(
          isA<FormatException>().having((e) => e.message, '', contains(why)),
        ),
      );
    }
    expect(store.routes, isEmpty);
  });

  test('how hard a route is follows from how much it climbs', () {
    for (final (grades, level) in [
      ([(5000.0, 0.0)], RouteLevel.easy),
      ([(5000.0, -5.0)], RouteLevel.easy),
      ([(1000.0, 5.0), (4000.0, 0.0)], RouteLevel.medium),
      ([(5000.0, 6.0)], RouteLevel.hard),
    ]) {
      final route = ownRoute((id: 'a', name: 'a', gpx: road(grades)));
      expect(route.level, level, reason: '$grades');
    }
  });

  test('routes are kept in files', () async {
    final directory = await Directory.systemTemp.createTemp('routes');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileRouteStore(() async => directory);

    await store.add((id: 'own-1', name: 'One', gpx: 'a\nb'));
    await store.add((id: 'own-2', name: 'Two', gpx: 'c'));
    expect(await store.list(), [
      (id: 'own-2', name: 'Two', gpx: 'c'),
      (id: 'own-1', name: 'One', gpx: 'a\nb'),
    ]);

    await store.delete('own-2');
    expect((await store.list()).single.name, 'One');
  });

  testWidgets('add a route, ride it, delete it', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryRouteStore();
    var file = 'nonsense';
    await tester.pumpWidget(
      app(
        FakeTrainer(),
        routes: store,
        pickRoute: () async => (name: 'hill.gpx', bytes: utf8.encode(file)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add a GPX file'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not a GPX file'), findsOneWidget);
    expect(store.routes, isEmpty);
    // The message goes away again.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    file = road([(3000, 5)]);
    await tester.tap(find.text('Add a GPX file'));
    await tester.pumpAndSettle();
    expect(find.text('hill'), findsOneWidget);
    expect(find.text('Hard · 3.0 km · 150 m up'), findsOneWidget);

    await tester.tap(find.text('hill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete route'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(RoutesScreen),
        matching: find.text('hill'),
      ),
      findsNothing,
    );
    expect(store.routes, isEmpty);
  });
}
