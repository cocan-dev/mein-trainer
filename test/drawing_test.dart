import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mein_trainer/drawing/drawn_route.dart';
import 'package:mein_trainer/drawing/heights.dart';
import 'package:mein_trainer/drawing/place_search.dart';
import 'package:mein_trainer/drawing/road_finder.dart';
import 'package:mein_trainer/drawing/route_draft.dart';
import 'package:mein_trainer/routes/gpx.dart';
import 'package:mein_trainer/routes/own_routes.dart';

import 'fake_drawing.dart';
import 'road.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

/// What the routing server answers for two stretches.
const _answer = '''
{"code":"Ok",
 "waypoints":[{"location":[6.0,45.0]},{"location":[6.0,45.01]},
              {"location":[6.01,45.01]}],
 "routes":[{"legs":[
   {"steps":[{"geometry":{"coordinates":[[6.0,45.0],[6.0,45.005]]}},
             {"geometry":{"coordinates":[[6.0,45.005],[6.0,45.01]]}},
             {"geometry":{"coordinates":[[6.0,45.01],[6.0,45.01]]}}]},
   {"steps":[{"geometry":{"coordinates":[[6.0,45.01],[6.01,45.01]]}}]}
 ]}]}''';

void main() {
  group('the road answer', () {
    test('holds a stretch between each two points', () {
      final road = parseRoad(_answer);

      expect(road.stops, hasLength(3));
      expect(road.legs, hasLength(2));
      // Where one step ends the next begins: kept once.
      expect(road.legs.first, hasLength(3));
      expect(road.legs.last.last, (lat: 45.01, lon: 6.01));
    });

    test('says so when there is no road', () {
      expect(
        () => parseRoad('{"code":"NoRoute"}'),
        throwsA(isA<RoadException>()),
      );
      expect(() => parseRoad('<html>'), throwsA(isA<RoadException>()));
    });

    test('is asked for once, and remembered', () async {
      var asked = 0;
      final find = osrmRoads(
        client: MockClient((request) async {
          asked++;
          expect(request.url.host, 'routing.openstreetmap.de');
          expect(request.url.path, contains('6.00000,45.00000;6.00000,45.01'));
          return http.Response(_answer, 200);
        }),
      );

      await find([north(0), north(1)]);
      await find([north(0), north(1)]);

      expect(asked, 1);
    });

    test('that does not come is told apart', () async {
      final find = osrmRoads(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );

      await expectLater(find([north(0), north(1)]), throwsA(noService));
    });
  });

  test('heights are asked in hundreds, and each place once', () async {
    final asked = <int>[];
    final find = openMeteoHeights(
      client: MockClient((request) async {
        final count = request.url.queryParameters['latitude']!
            .split(',')
            .length;
        asked.add(count);
        return http.Response(
          jsonEncode({'elevation': List.filled(count, 7)}),
          200,
        );
      }),
    );
    final places = [
      for (var i = 0; i < 130; i++) (lat: 45 + i * 0.001, lon: 6.0),
    ];

    expect(await find(places), List.filled(130, 7.0));
    expect(await find([places.first, places.last]), [7.0, 7.0]);
    expect(asked, [mostPlacesAsked, 30]);
  });

  test('a town search reads names and where they lie', () {
    final found = parsePlaces(
      '{"results":[{"name":"Innsbruck","admin1":"Tyrol","country":"Austria",'
      '"latitude":47.26,"longitude":11.39}]}',
    );

    expect(found.single.name, 'Innsbruck');
    expect(found.single.about, 'Tyrol, Austria');
    expect(found.single.place, (lat: 47.26, lon: 11.39));
    expect(parsePlaces('{}'), isEmpty);
  });

  group('a drawn route', () {
    test('is kept as a GPX file that remembers its points', () {
      final line = [
        for (var km = 0; km <= 2; km++)
          (lat: north(km).lat, lon: 6.0, ele: 500.0 + km * 20),
      ];
      final gpx = drawnGpx('Up & <down>', [north(0), north(2)], line);

      expect(drawnPoints(gpx), [north(0), north(2)]);
      expect(gpxName(gpx), 'Up & <down>');
      expect(parseGpx(gpx), hasLength(3));
      final route = ownRoute((id: 'own-1', name: 'Hill', gpx: gpx));
      expect(route.track.length, closeTo(2210, 20));
    });

    test('is told apart from a file added', () {
      expect(drawnPoints(road([(1000, 0)])), isNull);
    });
  });

  group('drawing', () {
    late FakeDrawing fake;
    late RouteDraft draft;

    setUp(() {
      fake = FakeDrawing();
      draft = RouteDraft(roads: fake.roads, heights: fake.heights);
    });
    tearDown(() => draft.dispose());

    Future<void> add(List<Place> places) async {
      for (final place in places) {
        draft.add(place);
        await settle();
      }
    }

    test('finds the road and how high it goes', () async {
      await add([north(0)]);
      expect(fake.asked, isEmpty);
      expect(draft.canSave, isFalse);

      await add([north(1)]);
      expect(draft.length, closeTo(1105, 2));
      expect(draft.track!.ascentLeft(0), closeTo(22, 1));
      expect(draft.line!.first.ele, closeTo(500, 0.1));
      expect(draft.canSave, isTrue);
    });

    test('moves, adds, turns round and deletes, and takes it back', () async {
      await add([north(0), north(2)]);

      draft.move(1, north(3));
      await settle();
      expect(draft.points, [north(0), north(3)]);

      draft.insert(0, north(1));
      await settle();
      expect(draft.points, [north(0), north(1), north(3)]);

      draft.reverse();
      await settle();
      expect(draft.points, [north(3), north(1), north(0)]);

      draft.delete(1);
      await settle();
      expect(draft.points, [north(3), north(0)]);

      draft.clear();
      await settle();
      expect(draft.points, isEmpty);
      expect(draft.length, 0);

      draft.undo();
      await settle();
      expect(draft.points, [north(3), north(0)]);
      expect(draft.canSave, isTrue);

      while (draft.canUndo) {
        draft.undo();
        await settle();
      }
      expect(draft.points, isEmpty);
    });

    test('keeps a round trip round', () async {
      await add([north(0), north(1), north(2)]);
      draft.backToStart();
      await settle();
      expect(draft.isLoop, isTrue);

      draft.move(0, north(3));
      await settle();
      expect(draft.points.first, north(3));
      expect(draft.points.last, north(3));

      draft.delete(0);
      await settle();
      expect(draft.points, [north(1), north(2), north(1)]);

      // With one other point left there is no round to keep.
      draft.delete(1);
      await settle();
      expect(draft.points, [north(1)]);
    });

    test('goes back when no road leads there', () async {
      await add([north(0), north(1)]);

      fake.noRoadThere = true;
      draft.add(north(9));
      await settle();

      expect(draft.points, [north(0), north(1)]);
      expect(draft.problem, noRoad.message);
      expect(draft.canSave, isTrue);

      // The failed change is not there to take back.
      fake.noRoadThere = false;
      draft.undo();
      await settle();
      expect(draft.points, [north(0)]);
      expect(draft.problem, isNull);
    });

    test('asks one thing at a time, then about the latest', () async {
      fake.hold = Completer();
      draft
        ..add(north(0))
        ..add(north(1))
        ..add(north(2))
        ..add(north(3));
      expect(fake.asked, hasLength(1));
      expect(draft.busy, isTrue);
      expect(draft.canSave, isFalse);

      fake.hold!.complete();
      await settle();

      expect(fake.asked, hasLength(2));
      expect(fake.asked.last, hasLength(4));
      expect(draft.legs, hasLength(3));
      expect(draft.canSave, isTrue);
    });

    test('can be cleared while the road is looked for', () async {
      fake.hold = Completer();
      draft
        ..add(north(0))
        ..add(north(1))
        ..clear();
      expect(draft.busy, isFalse);

      fake.hold!.complete();
      await settle();

      expect(draft.points, isEmpty);
      expect(draft.legs, isEmpty);
      expect(draft.track, isNull);
    });

    test('tries the heights again', () async {
      fake.noHeights = true;
      await add([north(0), north(1)]);
      expect(draft.problem, contains('heights'));
      expect(draft.canSave, isFalse);
      expect(draft.length, greaterThan(0));

      fake.noHeights = false;
      draft.retry();
      await settle();
      expect(draft.canSave, isTrue);
    });

    test('of a kept route tries the road again', () async {
      fake.noRoadThere = true;
      final kept = RouteDraft(
        roads: fake.roads,
        heights: fake.heights,
        points: [north(0), north(1)],
      );
      addTearDown(kept.dispose);
      await settle();
      expect(kept.points, [north(0), north(1)]);
      expect(kept.canSave, isFalse);

      fake.noRoadThere = false;
      kept.retry();
      await settle();
      expect(kept.canSave, isTrue);
    });
  });
}
