import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import 'format.dart';
import 'summary_screen.dart';

/// The rides recorded on this phone, newest first.
class RidesScreen extends StatefulWidget {
  const RidesScreen({super.key, required this.store, required this.exporter});

  final RideStore store;
  final RideExporter exporter;

  @override
  State<RidesScreen> createState() => _RidesScreenState();
}

class _RidesScreenState extends State<RidesScreen> {
  late Future<List<Ride>> _rides = _load();

  /// Leaves out what an app closed within the first minute left behind.
  Future<List<Ride>> _load() async => [
    for (final ride in await widget.store.list())
      if (!ride.isTooShort) ride,
  ];

  Future<void> _open(Ride ride) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _rides = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Past rides')),
      body: SafeArea(
        child: FutureBuilder<List<Ride>>(
          future: _rides,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('The rides cannot be read.'));
            }
            final rides = snapshot.data;
            if (rides == null) return const SizedBox.shrink();
            if (rides.isEmpty) {
              return const Center(child: Text('No rides yet.'));
            }
            return ListView.builder(
              itemCount: rides.length,
              itemBuilder: (context, i) {
                final ride = rides[i];
                return ListTile(
                  title: Text(formatDate(ride.start)),
                  subtitle: Text(
                    '${formatDuration(ride.movingTime)} · '
                    '${formatKm(ride.distanceM)} km',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(ride),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
