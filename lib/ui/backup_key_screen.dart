import 'package:material_ui/material_ui.dart';

import '../backup/your_data.dart';

/// Shows the key made for one backup, says what to do with it, and saves the
/// backup only once the rider says the key is safe. Nothing keeps the key:
/// leaving this screen drops it.
class BackupKeyScreen extends StatefulWidget {
  const BackupKeyScreen({super.key, required this.data, required this.backup});

  final YourData data;
  final NewBackup backup;

  @override
  State<BackupKeyScreen> createState() => _BackupKeyScreenState();
}

class _BackupKeyScreenState extends State<BackupKeyScreen> {
  bool _shown = false;
  bool _saved = false;
  bool _busy = false;
  bool _ticked = false;

  @override
  void initState() {
    super.initState();
    widget.data.secure.hide(true);
  }

  @override
  void dispose() {
    widget.data.secure.hide(false);
    super.dispose();
  }

  Future<void> _copy() async {
    await widget.data.secure.copySecret(widget.backup.key.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Key copied. Paste it in your password manager.'),
      ),
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    var saved = false;
    try {
      saved = await widget.data.saveBackup(widget.backup);
    } catch (error) {
      debugPrint('Saving the backup failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('That did not work. Nothing was saved.'),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = saved;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_saved ? 'Backup saved' : 'Your key for this backup'),
        automaticallyImplyLeading: !_saved,
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _saved ? _done(context) : _key(context),
          ),
        ),
      ),
    );
  }

  Widget _key(BuildContext context) {
    final theme = Theme.of(context);
    final key = widget.backup.key;
    final muted = theme.colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The phone just made this key, only for this backup. We don’t keep '
            'it. Not on this phone, not on a server. Nobody can get it back, '
            'not even us. If you lose it, this backup can never be opened.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _shown ? key.text : _masked(key.text),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 17,
                fontWeight: FontWeight.w600,
                height: 1.6,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Key ID: ${key.id}  (not secret, it is in the file name too)',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _shown = !_shown),
                  child: Text(_shown ? 'Hide' : 'Show'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _copy,
                  child: const Text('Copy the key'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _Heading('Keep it somewhere safe'),
          Card(
            child: Column(
              children: [
                _Tip(
                  yes: true,
                  words:
                      'Save it in your password manager, as a note called '
                      '“Col du Sofa backup ${key.id}”.',
                ),
                const _Tip(
                  yes: true,
                  words:
                      'Or write it on paper and keep it with your important '
                      'papers.',
                ),
                const _Tip(
                  yes: false,
                  words:
                      'Don’t send it in the same chat or email as the backup '
                      'file.',
                ),
                const _Tip(
                  yes: false,
                  words:
                      'Don’t screenshot it, or keep it in a notes app that '
                      'syncs to the cloud.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Why? ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(
                    text:
                        'Whoever has the file and the key can read everything in '
                        'it. Keep them in two different places.',
                  ),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _ticked,
            onChanged: (on) => setState(() => _ticked = on ?? false),
            title: const Text(
              'I saved the key. I know that without it nobody can open this '
              'backup.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _ticked && !_busy ? _save : null,
            child: Text(_busy ? 'Saving…' : 'Save the backup'),
          ),
        ],
      ),
    );
  }

  Widget _done(BuildContext context) {
    final theme = Theme.of(context);
    final backup = widget.backup;
    final (:rides, :routes) = backup.contents;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.folder_zip_outlined),
            title: Text(backup.name),
            subtitle: Text(
              '${_count(rides, 'ride')}, ${_count(routes, 'route')} and your '
              'profile',
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Locked with key ${backup.key.id}. To open it on any phone, you need '
          'that key.',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Next time you save a backup, you get a new key. When you delete '
          'this file, you can delete its key too.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

String _masked(String text) => text.replaceAll(RegExp('[0-9A-Z]'), '•');

String _count(int n, String thing) => n == 1 ? '1 $thing' : '$n ${thing}s';

class _Heading extends StatelessWidget {
  const _Heading(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
    child: Text(
      words,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _Tip extends StatelessWidget {
  const _Tip({required this.yes, required this.words});

  final bool yes;
  final String words;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            yes ? Icons.check : Icons.close,
            size: 20,
            color: yes ? const Color(0xff4fe08f) : theme.colorScheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(words, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
