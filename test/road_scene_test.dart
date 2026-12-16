import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/ui/road_scene.dart';

void main() {
  for (final slope in [6.0, 12.0, 20.0]) {
    testWidgets('at $slope % the road narrows into the hilltop', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view
        ..physicalSize = const Size(412, 915)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: RoadScene(
              slope: ValueNotifier(slope),
              speed: ValueNotifier(null),
              horizonAt: 0.47,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data;
      }))!;
      // How many pixels of asphalt there are in a row.
      int asphalt(int row) => [
        for (var x = 0; x < 412; x++)
          if (pixels.getUint32((row * 412 + x) * 4) == 0x262d3dff) x,
      ].length;
      final top = [
        for (var row = 0; row < 915; row++)
          if (asphalt(row) > 0) row,
      ].first;

      expect(asphalt(top + 12), lessThan(40));
      expect(asphalt(900), greaterThan(300));
    });
  }

  testWidgets('the road is only redrawn while something moves', (tester) async {
    final slope = ValueNotifier<double>(0);
    final speed = ValueNotifier<double?>(null);
    await tester.pumpWidget(
      MaterialApp(
        home: RoadScene(slope: slope, speed: speed),
      ),
    );
    await tester.pumpAndSettle();

    // A new slope swells into place, then the screen rests.
    slope.value = 8;
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();

    speed.value = 25;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    speed.value = 0;
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
