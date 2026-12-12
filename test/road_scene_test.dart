import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/road_scene.dart';

void main() {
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
