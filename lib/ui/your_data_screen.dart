import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../backup/keeper.dart';
import '../backup/your_data.dart';
import 'backup_key_screen.dart';
import 'open_backup_screen.dart';

/// Says what stays on the phone and what leaves it, and lets the rider keep a
/// copy, bring it back, switch what leaves off, or wipe it all.
class YourDataScreen extends StatelessWidget {
  const YourDataScreen({super.key, required this.data});

  final YourData data;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and privacy')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: data,
          builder: (context, _) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                children: [
                  _Heading('Stays on this phone'),
                  _OnThisPhone(data: data),
                  const SizedBox(height: 20),
                  _Heading('Leaves this phone'),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        SwitchListTile(
                          secondary: const Icon(Icons.wb_sunny_outlined),
                          title: const Text('The weather'),
                          subtitle: const Text(
                            'The rough area of your route goes to Open-Meteo. You feel the '
                            'wind on route rides.',
                          ),
                          value: data.sharing.weather,
                          onChanged: data.setWeather,
                        ),
                        SwitchListTile(
                          secondary: const Icon(Icons.tv),
                          title: const Text('Your TV'),
                          subtitle: const Text(
                            'Your ride and heart rate go to the TV over your wifi, locked '
                            'with a key only your phone and TV have. Off hides '
                            'the TV button.',
                          ),
                          value: data.sharing.tv,
                          onChanged: data.setTv,
                        ),
                      ],
                    ),
                  ),
                  if (data.sharing.tv) _PairedTvs(data: data),
                  const _Version(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which build this is, so a tester can say it when they report something.
class _Version extends StatelessWidget {
  const _Version();

  Future<String?> _read() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return 'Col du Sofa ${info.version} (build ${info.buildNumber})';
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _read(),
    builder: (context, snapshot) => Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        snapshot.data ?? '',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
    child: Text(
      words,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// What is kept here, with the ways to copy it, bring it back and wipe it.
class _OnThisPhone extends StatefulWidget {
  const _OnThisPhone({required this.data});

  final YourData data;

  @override
  State<_OnThisPhone> createState() => _OnThisPhoneState();
}

class _OnThisPhoneState extends State<_OnThisPhone> {
  bool _busy = false;

  void _say(String words) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(words)));

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } catch (error) {
      debugPrint('Your data failed: $error');
      if (mounted) _say('That did not work. Nothing was changed.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
    final backup = await widget.data.makeBackup();
    if (!mounted) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BackupKeyScreen(data: widget.data, backup: backup),
      ),
    );
  });

  Future<void> _restore() => _run(() async {
    final ChosenBackup? picked;
    try {
      picked = await widget.data.choose();
    } on BackupProblem catch (problem) {
      _say(switch (problem) {
        BackupProblem.notABackup => 'That file is not a Col du Sofa backup.',
        BackupProblem.newer =>
          'That backup comes from a newer app. Update this app first.',
        BackupProblem.badKey => 'That doesn’t look like a key.',
      });
      return;
    }
    if (picked == null || !mounted) return;
    final List<int> bytes;
    final Contents contents;
    final locked = picked.keyId != null;
    if (locked) {
      final opened = await Navigator.of(context)
          .push<({List<int> plain, Contents contents})>(
            MaterialPageRoute(
              builder: (_) =>
                  OpenBackupScreen(data: widget.data, chosen: picked!),
            ),
          );
      if (opened == null || !mounted) return;
      bytes = opened.plain;
      contents = opened.contents;
    } else {
      bytes = picked.bytes;
      contents = picked.contents!;
    }
    final (:rides, :routes) = contents;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bring this back?'),
        content: Text(
          '${locked ? 'The key fits. ' : ''}'
          '${_count(rides, 'ride')} and ${_count(routes, 'route')} will be '
          'added. Your weight, age and FTP become the ones in the backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await widget.data.restore(bytes);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Back: ${_count(rides, 'ride')} and ${_count(routes, 'route')}.',
        ),
      ),
    );
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  });

  Future<void> _erase() => _run(() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all my data?'),
        content: const Text(
          'Your rides, routes, weight, age, FTP and the TV you allowed will be '
          'gone from this phone. This cannot be undone. A backup you saved '
          'stays where you put it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete all my data'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final navigator = Navigator.of(context);
    await widget.data.eraseAll();
    navigator.popUntil((r) => r.isFirst);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.smartphone),
            title: Text('Rides, routes, weight and heart rate'),
            subtitle: Text('No account. We can’t see any of it.'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.upload),
                    label: const Text('Save a backup'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.download),
                    label: const Text('Restore'),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            title: Text(
              'Delete all my data',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            enabled: !_busy,
            onTap: _erase,
          ),
        ],
      ),
    );
  }
}

String _count(int n, String thing) => n == 1 ? '1 $thing' : '$n ${thing}s';

/// The TVs this phone has a key for, each with a way to let it go.
class _PairedTvs extends StatefulWidget {
  const _PairedTvs({required this.data});

  final YourData data;

  @override
  State<_PairedTvs> createState() => _PairedTvsState();
}

class _PairedTvsState extends State<_PairedTvs> {
  late Future<List<String>> _tvs = widget.data.pairedTvs();

  Future<void> _forget(String id) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget this TV?'),
        content: const Text(
          'The TV is told to forget this phone, if it can be reached. To use '
          'it again, you type a new code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forget this TV'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await widget.data.forgetTv(id);
    if (!mounted) return;
    final next = widget.data.pairedTvs();
    setState(() {
      _tvs = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _tvs,
    builder: (context, snapshot) {
      final tvs = snapshot.data ?? const <String>[];
      if (tvs.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final id in tvs)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Your TV'),
                  subtitle: Text(
                    'Locked. ID ${id.substring(0, id.length < 4 ? id.length : 4).toUpperCase()}',
                  ),
                  trailing: TextButton(
                    onPressed: () => _forget(id),
                    child: const Text('Forget'),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
