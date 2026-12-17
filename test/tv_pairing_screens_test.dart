import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_code.dart';
import 'package:mein_trainer/tv/tv_link.dart';

class _Link extends TvLink {
  _Link() : super.offline() {
    status.value = TvStatus.needsCode;
  }

  final typed = <String>[];
  CodeResult next = CodeResult.wrong;
  int stops = 0;

  @override
  Future<CodeResult> tryCode(String text) async {
    typed.add(text);
    if (next == CodeResult.wrong) triesLeft.value = 2;
    return next;
  }

  @override
  void stop() {
    stops++;
    status.value = TvStatus.off;
  }
}

void main() {
  group('on the phone', () {
    Future<_Link> open(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(412, 915)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final link = _Link();
      await tester.pumpWidget(
        MaterialApp(
          home: TvPairingCover(link: link, child: const Text('the app')),
        ),
      );
      await tester.pumpAndSettle();
      return link;
    }

    testWidgets('asks for the code only while the TV shows one', (
      tester,
    ) async {
      final link = await open(tester);
      expect(find.text('Type the code from your TV'), findsOneWidget);
      link.status.value = TvStatus.connected;
      await tester.pumpAndSettle();
      expect(find.text('Type the code from your TV'), findsNothing);
      expect(find.text('the app'), findsOneWidget);
    });

    testWidgets('groups what is typed and hands it over', (tester) async {
      final link = await open(tester);
      await tester.enterText(find.byType(TextField), 'k7qm 2xd4-pw9r!! zz');
      await tester.pump();
      expect(find.text('K7QM-2XD4-PW9R'), findsOneWidget);
      link.next = CodeResult.fits;
      await tester.tap(find.text('Pair with this TV'));
      await tester.pumpAndSettle();
      expect(link.typed, ['K7QM-2XD4-PW9R']);
    });

    testWidgets('says how many tries are left after a wrong code', (
      tester,
    ) async {
      final link = await open(tester);
      await tester.enterText(find.byType(TextField), 'AAAAAAAAAAAA');
      await tester.tap(find.text('Pair with this TV'));
      await tester.pumpAndSettle();
      expect(
        find.text('That code is not right. Check it on the TV. 2 tries left.'),
        findsOneWidget,
      );
      expect(link.status.value, TvStatus.needsCode);
    });

    testWidgets('says the TV made a new code after the last try', (
      tester,
    ) async {
      (await open(tester)).next = CodeResult.newCode;
      await tester.enterText(find.byType(TextField), 'AAAAAAAAAAAA');
      await tester.tap(find.text('Pair with this TV'));
      await tester.pumpAndSettle();
      expect(find.textContaining('the TV made a new code'), findsOneWidget);
      // What was typed is cleared for the new one.
      expect(find.text('AAAA-AAAA-AAAA'), findsNothing);
    });

    testWidgets('says so when what was typed is not a code', (tester) async {
      final link = await open(tester)
        ..next = CodeResult.notACode;
      await tester.enterText(find.byType(TextField), 'AB');
      await tester.tap(find.text('Pair with this TV'));
      await tester.pumpAndSettle();
      expect(find.text('A code has 12 letters and numbers.'), findsOneWidget);
      expect(link.typed, ['AB']);
    });

    testWidgets('lets go when the rider cancels', (tester) async {
      final link = await open(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(link.stops, 1);
      expect(find.text('Type the code from your TV'), findsNothing);
    });
  });

  group('on the TV', () {
    testWidgets('shows who wants in, the code, and can be cancelled', (
      tester,
    ) async {
      var cancelled = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: TvCode(
            TvPairing(
              name: 'Pixel 10',
              code: 'K7QM-2XD4-PW9R',
              cancel: () => cancelled++,
            ),
          ),
        ),
      );
      expect(find.text('“Pixel 10” wants to show rides here'), findsOneWidget);
      expect(find.text('K7QM-2XD4-PW9R'), findsOneWidget);
      expect(find.text('It works once, for 2 minutes.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      expect(cancelled, 1);
    });
  });
}
