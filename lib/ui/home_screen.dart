import 'package:material_ui/material_ui.dart';

import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import '../workouts/workout.dart';
import 'ride_library.dart';
import 'rides_screen.dart';
import 'scan_screen.dart';
import 'summary_screen.dart';
import 'workouts_screen.dart';

/// The tabs shown while not riding. The ride screen covers them.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.ble,
    required this.trainer,
    required this.heartRate,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _library = RideLibrary(widget.store, widget.settings);
  int _tab = 0;

  /// Picked on the Workouts tab, waiting for the trainer.
  Workout? _workout;

  @override
  void initState() {
    super.initState();
    _library.refresh();
  }

  @override
  void dispose() {
    _library.dispose();
    super.dispose();
  }

  void _show(int tab) => setState(() => _tab = tab);

  void _start(Workout workout) => setState(() {
    _workout = workout;
    _tab = 0;
  });

  void _forgetWorkout() => setState(() => _workout = null);

  Future<void> _openRide(Ride ride) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
        ),
      ),
    );
    await _library.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back goes to the Ride tab before it leaves the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            TickerMode(
              enabled: _tab == 0,
              child: ScanScreen(
                ble: widget.ble,
                trainer: widget.trainer,
                heartRate: widget.heartRate,
                visible: _tab == 0,
                store: widget.store,
                exporter: widget.exporter,
                settings: widget.settings,
                keepAwake: widget.keepAwake,
                library: _library,
                onOpenRide: _openRide,
                workout: _workout,
                onWorkoutOver: _forgetWorkout,
              ),
            ),
            WorkoutsScreen(
              library: _library,
              settings: widget.settings,
              onStart: _start,
            ),
            RidesScreen(
              library: _library,
              now: widget.trainer.now,
              onOpen: _openRide,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _show,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.directions_bike),
              label: 'Ride',
            ),
            NavigationDestination(
              icon: Icon(Icons.fitness_center),
              label: 'Workouts',
            ),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          ],
        ),
      ),
    );
  }
}
