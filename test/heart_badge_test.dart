import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ui/heart_badge.dart';

void main() {
  testWidgets('beats only while there is a reading', (tester) async {
    final bpm = ValueNotifier<int?>(null);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: HeartBadge(bpm: bpm)),
      ),
    );
    double size() => tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byType(HeartBadge),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);

    bpm.value = 60; // one beat a second
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(size(), closeTo(1.35, 0.01));
    await tester.pump(const Duration(milliseconds: 600));
    expect(size(), 1);

    bpm.value = null;
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(size(), 1);
  });
}
