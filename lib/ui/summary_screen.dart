import 'package:material_ui/material_ui.dart';

import '../rides/fit.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import 'format.dart';
import 'ride_card.dart';

/// One recorded ride: its numbers, then keeping, exporting or removing it.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({
    super.key,
    required this.ride,
    required this.store,
    required this.exporter,
    this.ftp,
  });

  /// Colors the graph of the effort; null when never entered.
  final int? ftp;

  final Ride ride;
  final RideStore store;
  final RideExporter exporter;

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
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    String value(int? v, String unit) => v == null ? '–' : '$v $unit';
    final rows = [
      ('Highest power', value(ride.maxPowerW, 'W')),
      ('Average cadence', value(ride.averageCadenceRpm, 'rpm')),
      ('Highest cadence', value(ride.maxCadenceRpm, 'rpm')),
      ('Average speed', '${ride.averageSpeedKmh.toStringAsFixed(1)} km/h'),
      if (ride.averageHeartRate != null) ...[
        ('Average heart rate', value(ride.averageHeartRate, 'bpm')),
        ('Highest heart rate', value(ride.maxHeartRate, 'bpm')),
      ],
    ];
    Widget figure(String number, String name) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              number,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            name,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: quiet),
          ),
        ],
      ),
    );
    final actions = _saved
        ? [
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _attempt(_share),
                  child: const Text('Share'),
                ),
                TextButton(
                  onPressed: () => _attempt(_saveFile),
                  child: const Text('Save for Strava or Garmin'),
                ),
              ],
            ),
          ]
        : [
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () => _attempt(_keep),
              child: const Text('Save ride'),
            ),
            TextButton(onPressed: _remove, child: const Text('Discard')),
          ];
    return Scaffold(
      appBar: AppBar(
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
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(
                    ride.label?.name ?? 'Ride',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatLongDate(ride.start),
                    style: theme.textTheme.bodyLarge?.copyWith(color: quiet),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 18,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          figure(formatLength(ride.movingTime), 'moving time'),
                          figure(
                            (ride.distanceM / 1000).toStringAsFixed(1),
                            'km',
                          ),
                          figure(
                            ride.averagePowerW?.toString() ?? '–',
                            'watts average',
                          ),
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'How hard you rode',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 14),
                          ExcludeSemantics(
                            child: SizedBox(
                              height: 96,
                              child: CustomPaint(
                                painter: PowerGraph(
                                  ride,
                                  widget.ftp,
                                  theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                          if (widget.ftp != null) ...[
                            const SizedBox(height: 12),
                            const EffortLegend(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Column(
                        children: [
                          for (final (label, text) in rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                spacing: 8,
                                children: [
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: TextStyle(color: quiet),
                                    ),
                                  ),
                                  Text(
                                    text,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
