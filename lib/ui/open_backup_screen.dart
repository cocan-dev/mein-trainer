import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../backup/keeper.dart';
import '../backup/sealed.dart';
import '../backup/your_data.dart';

/// Asks for the key of a locked backup, and opens it with that. Pops with
/// what is inside, or nothing when the rider gives up.
class OpenBackupScreen extends StatefulWidget {
  const OpenBackupScreen({super.key, required this.data, required this.chosen});

  final YourData data;
  final ChosenBackup chosen;

  @override
  State<OpenBackupScreen> createState() => _OpenBackupScreenState();
}

class _OpenBackupScreenState extends State<OpenBackupScreen> {
  final _field = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.data.secure.hide(true);
  }

  @override
  void dispose() {
    widget.data.secure.hide(false);
    _field.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || !mounted) return;
    setState(() {
      _field.text = text.trim();
      _problem = null;
    });
  }

  Future<void> _open() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final id = widget.chosen.keyId;
    String? problem;
    ({List<int> plain, Contents contents})? opened;
    try {
      opened = await widget.data.open(widget.chosen, _field.text);
    } on BackupProblem {
      problem =
          'That doesn’t look like a key. A key has 52 letters and '
          'numbers.';
    } on WrongKey catch (wrong) {
      problem =
          'That is key ${wrong.got}. This backup needs key ${wrong.needs}.';
    } on DamagedBackup {
      problem =
          'The key $id is the right one, but the file is damaged and cannot '
          'be opened.';
    } catch (error) {
      debugPrint('Opening the backup failed: $error');
      problem = 'That did not work. Nothing was changed.';
    }
    if (!mounted) return;
    if (opened != null) {
      Navigator.of(context).pop(opened);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = widget.chosen.keyId;
    return Scaffold(
      appBar: AppBar(title: const Text('Open this backup')),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_zip_outlined),
                    title: Text(widget.chosen.name),
                    subtitle: Text('Locked with key $id'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Paste key $id from your password manager. This phone '
                  'doesn’t have it.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _field,
                  autofocus: true,
                  enabled: !_busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Paste the key here',
                    errorText: _problem,
                    errorMaxLines: 3,
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      icon: const Icon(Icons.content_paste),
                      onPressed: _busy ? null : _paste,
                    ),
                  ),
                  onChanged: (_) {
                    if (_problem != null) setState(() => _problem = null);
                  },
                  onSubmitted: (_) => _open(),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _open,
                  child: Text(_busy ? 'Opening…' : 'Open'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
