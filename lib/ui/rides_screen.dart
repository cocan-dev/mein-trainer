import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import 'format.dart';
import 'ride_card.dart';
import 'ride_library.dart';

/// The History tab: the rides recorded on this phone, month by month.
class RidesScreen extends StatelessWidget {
  const RidesScreen({
    super.key,
    required this.library,
    required this.now,
    required this.onOpen,
  });

  final RideLibrary library;
  final DateTime Function() now;
  final void Function(Ride) onOpen;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          if (library.failed) {
            return const Center(child: Text('The rides cannot be read.'));
          }
          final rides = library.rides;
          if (rides == null) return const SizedBox.shrink();
          if (rides.isEmpty) return const _NoRides();
          final today = now();
          // Month headings and rides in one list, so only visible ones build.
          final items = <Object>[if (library.ftp != null) const EffortLegend()];
          for (final month in _byMonth(rides)) {
            items
              ..add(_heading(month, today))
              ..addAll(month);
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            itemCount: items.length,
            itemBuilder: (context, i) => switch (items[i]) {
              final Ride ride => RideCard(
                key: ValueKey(ride.id),
                ride: ride,
                ftp: library.ftp,
                now: today,
                onTap: () => onOpen(ride),
              ),
              final EffortLegend legend => Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: legend,
              ),
              final heading => Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(
                  heading as String,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            },
          );
        },
      ),
    );
  }

  /// [rides] are newest first, so each month is one stretch of them.
  static List<List<Ride>> _byMonth(List<Ride> rides) {
    final months = <List<Ride>>[];
    int? current;
    for (final ride in rides) {
      final start = ride.start.toLocal();
      final month = start.year * 12 + start.month;
      if (month != current) months.add([]);
      current = month;
      months.last.add(ride);
    }
    return months;
  }

  static String _heading(List<Ride> month, DateTime today) {
    final total = month.fold(Duration.zero, (sum, r) => sum + r.movingTime);
    final count = month.length == 1 ? '1 ride' : '${month.length} rides';
    return '${formatMonth(month.first.start, today)} · $count · '
        '${formatTotal(total)}';
  }
}

class _NoRides extends StatelessWidget {
  const _NoRides();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            const Icon(Icons.history, size: 48),
            Text(
              'No rides yet.',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'Ride, then save it at the end, and it appears here.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
