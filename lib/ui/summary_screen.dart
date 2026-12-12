import 'package:material_ui/material_ui.dart';

import '../rides/fit.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import 'format.dart';

/// One recorded ride: its numbers, the FIT file, and deleting it.
class SummaryScreen extends StatelessWidget {
  const SummaryScreen({
    super.key,
    required this.ride,
    required this.store,
    required this.exporter,
  });

  final Ride ride;
  final RideStore store;
  final RideExporter exporter;

  Future<void> _export(
    BuildContext context,
    Future<String?> Function() export,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      message = await export();
    } catch (error) {
      debugPrint('Export failed: $error');
      message = 'That did not work. The ride is still on this phone.';
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<String?> _save() async {
    final name = fitFileName(ride.start);
    final saved = await exporter.save(name, encodeFit(ride));
    return saved ? 'Saved $name' : null;
  }

  Future<String?> _share() async {
    await exporter.share(fitFileName(ride.start), encodeFit(ride));
    return null;
  }

  Future<void> _delete(BuildContext context) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete ride?'),
        content: const Text('It cannot be brought back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (delete != true) return;
    await store.delete(ride.id);
    if (context.mounted) Navigator.pop(context);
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
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(formatDate(ride.start)),
        actions: [
          IconButton(
            tooltip: 'Delete ride',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final (label, text) in rows)
              ListTile(
                title: Text(label),
                trailing: Text(
                  text,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _export(context, _save),
              icon: const Icon(Icons.download),
              label: const Text('Save FIT file'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _export(context, _share),
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }
}
