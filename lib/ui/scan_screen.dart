import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ble/ble_transport.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import 'ride_screen.dart';
import 'rides_screen.dart';
import 'summary_screen.dart';

/// Finds the trainer and connects to it.
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.ble,
    required this.trainer,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const _scanTime = Duration(seconds: 20);

  final _found = <String, FoundDevice>{};
  StreamSubscription<FoundDevice>? _scan;
  Timer? _scanTimer;
  bool _scanning = false;
  String? _connectingTo;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _startScan();
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    _scan?.cancel();
    super.dispose();
  }

  Future<void> _startScan() async {
    await _stopScan();
    if (!mounted) return;
    setState(() {
      _found.clear();
      _problem = null;
      _scanning = true;
    });
    try {
      await widget.ble.prepare();
      if (!mounted || !_scanning) return;
      _scan = widget.ble.scanForTrainers().listen(
        (device) => setState(() => _found[device.id] = device),
        onError: _scanFailed,
      );
      _scanTimer = Timer(_scanTime, () async {
        await _stopScan();
        if (mounted) setState(() {});
      });
    } catch (error) {
      _scanFailed(error);
    }
  }

  void _scanFailed(Object error) {
    _stopScan();
    if (!mounted) return;
    setState(() {
      _problem = error is BleProblem
          ? error.message
          : 'Bluetooth scan failed. Turn Bluetooth off and on, then retry.';
    });
  }

  Future<void> _stopScan() async {
    _scanning = false;
    _scanTimer?.cancel();
    final scan = _scan;
    _scan = null;
    await scan?.cancel();
  }

  Future<void> _connect(FoundDevice device) async {
    await _stopScan();
    if (!mounted) return;
    setState(() {
      _connectingTo = device.id;
      _problem = null;
    });
    await widget.trainer.connect(device.id);
    if (!mounted) return;
    setState(() => _connectingTo = null);
    if (widget.trainer.link.value != LinkState.connected) {
      setState(() => _problem = widget.trainer.problem.value);
      return;
    }
    final navigator = Navigator.of(context);
    final ride = await navigator.push(
      MaterialPageRoute<Ride>(
        builder: (_) => RideScreen(
          trainer: widget.trainer,
          store: widget.store,
          exporter: widget.exporter,
          settings: widget.settings,
          keepAwake: widget.keepAwake,
        ),
      ),
    );
    if (ride != null && mounted) {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => SummaryScreen(
            ride: ride,
            store: widget.store,
            exporter: widget.exporter,
            discardOnLeave: true,
          ),
        ),
      );
    }
    if (mounted) await _startScan();
  }

  void _showRides() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            RidesScreen(store: widget.store, exporter: widget.exporter),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _connectingTo != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect your trainer'),
        actions: [
          IconButton(
            tooltip: 'Past rides',
            icon: const Icon(Icons.history),
            onPressed: busy ? null : _showRides,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_problem != null)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_problem!),
                ),
              ),
            if (_scanning)
              const ListTile(
                leading: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                title: Text('Looking for trainers…'),
                subtitle: Text('Pedal a few turns to wake the trainer.'),
              )
            else if (_found.isEmpty && _problem == null && !busy)
              const ListTile(title: Text('No trainer found.')),
            for (final device in _found.values)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.directions_bike),
                  title: Text(device.name),
                  trailing: _connectingTo == device.id
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: busy ? null : () => _connect(device),
                ),
              ),
            const SizedBox(height: 16),
            if (!_scanning && !busy)
              FilledButton.icon(
                onPressed: _startScan,
                icon: const Icon(Icons.refresh),
                label: const Text('Search again'),
              ),
          ],
        ),
      ),
    );
  }
}
