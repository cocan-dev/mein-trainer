import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/drawing/drawn_route.dart';
import 'package:mein_trainer/ui/draw_route_screen.dart';

import 'fake_drawing.dart';
import 'memory_route_store.dart';

void main() {
  late FakeDrawing fake;
  late MemoryRouteStore store;
  var time = DateTime(2026, 12, 13, 12);

  setUp(() {
    fake = FakeDrawing();
    store = MemoryRouteStore();
  });

  /// Opens the screen from a page under it, as the Routes tab does.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(412, 915),
    String? editing,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (context) => DrawRouteScreen(
                  drawing: fake.drawing,
                  store: store,
                  now: () => time,
                  editing: editing == null ? null : store.routes[editing],
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  bool enabled<T extends ButtonStyleButton>(WidgetTester tester, String text) =>
      tester.widget<T>(find.widgetWithText(T, text)).onPressed != null;

  Future<void> draw(WidgetTester tester, List<int> km) async {
    for (final at in km) {
      fake.view.onTap(north(at));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('draws, names and saves a route', (tester) async {
    await open(tester);
    // Nothing to press before there is a route.
    expect(find.text('Touch where your ride starts'), findsOneWidget);
    expect(find.text('Save route'), findsNothing);

    await draw(tester, [0]);
    expect(find.text('Touch where your ride starts'), findsNothing);
    expect(enabled<FilledButton>(tester, 'Save route'), isFalse);

    await draw(tester, [3]);
    expect(find.textContaining('3.3'), findsOneWidget);
    expect(find.textContaining('m up'), findsOneWidget);

    await tap(tester, 'Save route');
    await tester.enterText(find.byType(TextField), 'North  road');
    await tap(tester, 'Save');

    expect(find.text('open'), findsOneWidget);
    final stored = store.routes.values.single;
    expect(stored.name, 'North road');
    expect(drawnPoints(stored.gpx), [north(0), north(3)]);
  });

  testWidgets('deletes a tapped point', (tester) async {
    await open(tester);
    await draw(tester, [0, 1, 2]);

    fake.view.onTapPoint(1);
    await tester.pumpAndSettle();
    expect(find.text('Point 2'), findsOneWidget);
    expect(fake.view.selected, 1);

    await tap(tester, 'Delete point');
    expect(fake.view.points, [north(0), north(2)]);
    expect(find.text('Back to start'), findsOneWidget);

    await tap(tester, 'Undo');
    expect(fake.view.points, hasLength(3));
  });

  testWidgets('moves a point and takes another road', (tester) async {
    await open(tester);
    await draw(tester, [0, 3]);

    fake.view.onMovePoint(1, north(4));
    await tester.pumpAndSettle();
    fake.view.onLeg(0, north(2));
    await tester.pumpAndSettle();
    expect(fake.view.points, [north(0), north(2), north(4)]);

    await tap(tester, 'Back to start');
    expect(fake.view.points.last, north(0));
    await tap(tester, 'Other way round');
    await tap(tester, 'Clear all');
    expect(fake.view.points, isEmpty);
  });

  testWidgets('asks before leaving with a drawing', (tester) async {
    await open(tester);
    await draw(tester, [0, 1]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tap(tester, 'Stay');
    expect(find.text('Save route'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Leave');
    expect(find.text('open'), findsOneWidget);
    expect(store.routes, isEmpty);
  });

  testWidgets('leaves at once when nothing was drawn', (tester) async {
    await open(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('changes a kept route', (tester) async {
    await open(tester);
    await draw(tester, [0, 1]);
    await tap(tester, 'Save route');
    await tap(tester, 'Save');
    final first = store.routes.values.single;

    time = time.add(const Duration(minutes: 1));
    await tester.pumpWidget(const SizedBox());
    await open(tester, editing: first.id);
    expect(find.text('Change a route'), findsOneWidget);
    expect(fake.view.points, [north(0), north(1)]);
    expect(fake.view.aim.value.places, [north(0), north(1)]);

    // Saving as it was keeps it, and its best times with it.
    await tap(tester, 'Save route');
    await tap(tester, 'Save');
    expect(store.routes.keys.single, first.id);

    await tester.pumpWidget(const SizedBox());
    await open(tester, editing: first.id);
    fake.view.onMovePoint(1, north(2));
    await tester.pumpAndSettle();
    await tap(tester, 'Save route');
    await tap(tester, 'Save');

    // A changed road is a new one, in place of the old.
    expect(store.routes.keys.single, isNot(first.id));
    expect(drawnPoints(store.routes.values.single.gpx), [north(0), north(2)]);
  });

  testWidgets('looks at a town that was searched for', (tester) async {
    fake.places = [
      (name: 'Sella', about: 'South Tyrol, Italy', place: north(7)),
    ];
    await open(tester);

    await tap(tester, 'Search for a town');
    await tester.enterText(find.byType(TextField), 'Sella');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'South Tyrol, Italy'));
    await tester.pumpAndSettle();

    expect(fake.view.aim.value.places, [north(7)]);
  });

  testWidgets('says when there is no road, or no heights', (tester) async {
    await open(tester);
    await draw(tester, [0]);
    fake.noRoadThere = true;
    await draw(tester, [1]);
    expect(find.text('No road found there.'), findsOneWidget);
    expect(fake.view.points, [north(0)]);

    fake
      ..noRoadThere = false
      ..noHeights = true;
    await draw(tester, [1]);
    expect(find.textContaining('heights'), findsOneWidget);
    fake.noHeights = false;
    await tap(tester, 'Try again');
    expect(enabled<FilledButton>(tester, 'Save route'), isTrue);
  });

  for (final size in const [Size(360, 640), Size(915, 412), Size(320, 568)]) {
    testWidgets('fits $size', (tester) async {
      await open(tester, size: size);
      await draw(tester, [0, 2]);
      expect(tester.takeException(), isNull);
      fake.view.onTapPoint(1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
