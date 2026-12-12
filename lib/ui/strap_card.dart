import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart' show LinkState;

/// The heart rate strap on the Ride tab: add one, see it working, forget it.
class StrapCard extends StatelessWidget {
  const StrapCard({
    super.key,
    required this.ble,
    required this.monitor,
    required this.settings,
  });

  final BleTransport ble;
  final HeartRateMonitor monitor;
  final SettingsStore settings;

  Future<void> _add(BuildContext context) async {
    final strap = await showModalBottomSheet<FoundDevice>(
      context: context,
      showDragHandle: true,
      builder: (_) => _StrapPicker(ble: ble),
    );
    if (strap == null) return;
    await _remember(strap);
    await monitor.use(strap);
  }

  Future<void> _forget() async {
    await _remember(null);
    await monitor.forget();
  }

  Future<void> _remember(FoundDevice? strap) async {
    try {
      await settings.writeDevice(DeviceRole.strap, strap);
    } catch (error) {
      debugPrint('Remembering the strap failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([monitor.strap, monitor.link, monitor.bpm]),
      builder: (context, _) {
        final strap = monitor.strap.value;
        if (strap == null) {
          return Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.favorite_border),
              title: const Text('Add heart rate strap'),
              trailing: const Icon(Icons.add),
              onTap: () => _add(context),
            ),
          );
        }
        final bpm = monitor.bpm.value;
        return Card(
          child: ListTile(
            leading: Icon(
              Icons.favorite,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(strap.name),
            subtitle: Text(
              monitor.link.value != LinkState.connected
                  ? 'Looking for it…'
                  : bpm == null
                  ? 'Connected, no reading yet'
                  : '$bpm bpm',
            ),
            trailing: IconButton(
              tooltip: 'Forget strap',
              icon: const Icon(Icons.close),
              onPressed: _forget,
            ),
          ),
        );
      },
    );
  }
}

/// Lists the straps in reach. Closes with the one tapped.
class _StrapPicker extends StatefulWidget {
  const _StrapPicker({required this.ble});

  final BleTransport ble;

  @override
  State<_StrapPicker> createState() => _StrapPickerState();
}

class _StrapPickerState extends State<_StrapPicker> {
  final _found = <String, FoundDevice>{};
  StreamSubscription<FoundDevice>? _scan;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _scan?.cancel();
    super.dispose();
  }

  Future<void> _search() async {
    try {
      await widget.ble.prepare();
      if (!mounted) return;
      _scan = widget.ble.scanForHeartRate().listen(
        (strap) => setState(() => _found[strap.id] = strap),
        onError: _failed,
      );
    } catch (error) {
      _failed(error);
    }
  }

  void _failed(Object error) {
    if (!mounted) return;
    setState(() {
      _problem = error is BleProblem
          ? error.message
          : 'Bluetooth scan failed. Turn Bluetooth off and on, then retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 240),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('Straps nearby', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(_problem ?? 'Wear your strap so that it switches on.'),
            const SizedBox(height: 12),
            for (final strap in _found.values)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  title: Text(strap.name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(context, strap),
                ),
              ),
            if (_found.isEmpty && _problem == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
