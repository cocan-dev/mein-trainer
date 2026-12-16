import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/report/reporter.dart';
import 'package:mein_trainer/ui/report_screen.dart';

class _FakeReporter implements Reporter {
  _FakeReporter({this.hasEmail = true});

  final bool hasEmail;
  final sent = <String>[];

  @override
  Future<AppInfo> about() async =>
      (phone: 'Google Pixel 10, Android 16', version: '1.1.0');

  @override
  Future<bool> email({
    required String to,
    required String subject,
    required String body,
  }) async {
    if (hasEmail) sent.add(body);
    return hasEmail;
  }
}

void main() {
  Future<void> open(
    WidgetTester tester,
    Reporter reporter, {
    String? trainer,
    String? error,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            ReportScope(reporter: reporter, child: child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                openReport(context, trainer: trainer, error: error),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('writes what happened, with the phone and the trainer', (
    tester,
  ) async {
    final reporter = _FakeReporter();
    await open(tester, reporter, trainer: 'KICKR 1234', error: 'timed out');
    await tester.enterText(find.byType(TextField), 'No hills');
    await tester.tap(find.text('Write the email'));
    await tester.pumpAndSettle();

    expect(
      reporter.sent.single,
      'No hills\n\n---\nApp: 1.1.0\nPhone: Google Pixel 10, Android 16'
      '\nTrainer: KICKR 1234\nError: timed out',
    );
    expect(find.text('What happened?'), findsNothing);
  });

  testWidgets('leaves out what is not known', (tester) async {
    final reporter = _FakeReporter();
    await open(tester, reporter);
    await tester.tap(find.text('Write the email'));
    await tester.pumpAndSettle();

    expect(reporter.sent.single, isNot(contains('Trainer')));
    expect(reporter.sent.single, isNot(contains('Error')));
  });

  testWidgets('keeps the message when there is no email app', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(tester, _FakeReporter(hasEmail: false));
    await tester.enterText(find.byType(TextField), 'No hills');
    await tester.tap(find.text('Write the email'));
    await tester.pumpAndSettle();

    expect(copied, startsWith('No hills'));
    expect(find.textContaining('No email app found'), findsOneWidget);
  });
}
