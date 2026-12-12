import 'package:material_ui/material_ui.dart';

import '../rides/fit.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import 'format.dart';

/// One recorded ride: its numbers, then keeping, exporting or removing it.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.ride,
    required this.store,
    required this.exporter,
    this.discardOnLeave = false,
  });

  final Ride ride;
  final RideStore store;
  final RideExporter exporter;

  /// Set right after recording: leaving without saving throws the ride away,
  /// after asking.
  final bool discardOnLeave;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  Ride get ride => widget.ride;
  late bool _saved = ride.saved;

  Future<void> _attempt(Future<String?> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      message = await action();
    } catch (error) {
      debugPrint('Ride action failed: $error');
      message = 'That did not work. The ride is still on this phone.';
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<String?> _keep() async {
    await widget.store.save(ride.id);
    if (mounted) setState(() => _saved = true);
    return 'Ride saved';
  }

  Future<String?> _saveFile() async {
    final name = fitFileName(ride.start);
    final saved = await widget.exporter.save(name, encodeFit(ride));
    return saved ? 'Saved $name' : null;
  }

  Future<String?> _share() async {
    await widget.exporter.share(fitFileName(ride.start), encodeFit(ride));
    return null;
  }

  Future<void> _remove() async {
    final word = _saved ? 'Delete' : 'Discard';
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$word ride?'),
        content: const Text('It cannot be brought back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(word),
          ),
        ],
      ),
    );
    if (remove != true) return;
    await widget.store.delete(ride.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    String value(int? v, String unit) => v == null ? '–' : '$v $unit';
    final rows = [
      ('Moving time', formatDuration(ride.movingTime)),
      ('Distance', '${formatKm(ride.distanceM)} km'),
      ('Average power', value(ride.averagePowerW, 'W')),
      ('Highest power', value(ride.maxPowerW, 'W')),
      ('Average cadence', value(ride.averageCadenceRpm, 'rpm')),
      ('Highest cadence', value(ride.maxCadenceRpm, 'rpm')),
      ('Average speed', '${ride.averageSpeedKmh.toStringAsFixed(1)} km/h'),
      if (ride.averageHeartRate != null) ...[
        ('Average heart rate', value(ride.averageHeartRate, 'bpm')),
        ('Highest heart rate', value(ride.maxHeartRate, 'bpm')),
      ],
    ];
    return PopScope(
      canPop: _saved || !widget.discardOnLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _remove();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(formatDate(ride.start)),
          actions: [
            if (_saved)
              IconButton(
                tooltip: 'Delete ride',
                icon: const Icon(Icons.delete_outline),
                onPressed: _remove,
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final (label, text) in rows)
                ListTile(
                  dense: true,
                  title: Text(label),
                  trailing: Text(
                    text,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              const SizedBox(height: 16),
              if (_saved) ...[
                FilledButton.icon(
                  onPressed: () => _attempt(_saveFile),
                  icon: const Icon(Icons.download),
                  label: const Text('Save FIT file'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _attempt(_share),
                  icon: const Icon(Icons.share),
                  label: const Text('Share'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: () => _attempt(_keep),
                  icon: const Icon(Icons.check),
                  label: const Text('Save ride'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _remove,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Discard'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
