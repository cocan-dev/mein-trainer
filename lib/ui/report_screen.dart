import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../report/reporter.dart';

/// Opens the page for reporting a problem. [trainer] is the trainer's name if
/// one is known, [error] the technical side of what just went wrong.
Future<void> openReport(
  BuildContext context, {
  String? trainer,
  String? error,
}) {
  final reporter = ReportScope.of(context);
  if (reporter == null) return Future.value();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          ReportScreen(reporter: reporter, trainer: trainer, error: error),
    ),
  );
}

/// One box to say what happened, and what will go along with it.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.reporter,
    this.trainer,
    this.error,
  });

  final Reporter reporter;
  final String? trainer;
  final String? error;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _words = TextEditingController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<String> _body() async {
    AppInfo? about;
    try {
      about = await widget.reporter.about();
    } catch (error) {
      debugPrint('Asking about the phone failed: $error');
    }
    String line(String name, String? value) =>
        value == null || value.isEmpty ? '' : '\n$name: $value';
    return '${_words.text.trim()}\n\n---'
        '${line('App', about?.version)}'
        '${line('Phone', about?.phone)}'
        '${line('Trainer', widget.trainer)}'
        '${line('Error', widget.error)}';
  }

  Future<void> _write() async {
    final body = await _body();
    var opened = false;
    try {
      opened = await widget.reporter.email(
        to: reportAddress,
        subject: 'Mein Trainer: a problem or an idea',
        body: body,
      );
    } catch (error) {
      debugPrint('Opening the email app failed: $error');
    }
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop();
      return;
    }
    await Clipboard.setData(ClipboardData(text: body));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          reportAddress.isEmpty
              ? 'No email app found. Your message is copied, so you can paste '
                    'it wherever you write to us.'
              : 'No email app found. Your message is copied: paste it into an '
                    'email to $reportAddress',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: box.maxHeight - 16,
                maxWidth: 560,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'What happened?',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _words,
                        minLines: 5,
                        maxLines: 10,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText:
                              'It found my trainer, but the hills don’t get '
                              'harder…',
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        widget.error == null
                            ? 'We’ll add your phone model, your trainer model '
                                  'and the app version.'
                            : 'We’ll add your phone model, your trainer model, '
                                  'the app version and the error message.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: quiet,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Not your rides, your weight or where you are. You see '
                        'the email before it’s sent.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: quiet,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: SizedBox(
                      height: 58,
                      child: FilledButton(
                        onPressed: _write,
                        child: const Text('Write the email'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
