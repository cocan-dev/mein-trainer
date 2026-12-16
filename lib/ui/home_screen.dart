import 'package:material_ui/material_ui.dart';

import '../weather/weather.dart';
import 'route_map.dart';
import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import '../routes/pick_gpx.dart';
import '../routes/route_store.dart';
import '../routes/race.dart';
import '../routes/route_ride.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../workouts/workout.dart';
import 'ride_library.dart';
import 'rides_screen.dart';
import 'routes_screen.dart';
import 'scan_screen.dart';
import 'setup_screen.dart';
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
    required this.routes,
    required this.pickRoute,
    required this.keepAwake,
    this.weather,
    this.drawing,
    this.setUp,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final RouteStore routes;
  final PickRoute pickRoute;
  final Future<void> Function(bool) keepAwake;
  final WeatherSource? weather;
  final Drawing? drawing;

  /// How the first-time setup ended, when it has just been gone through.
  final SetupEnd? setUp;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _library = RideLibrary(widget.store, widget.settings);
  int _tab = 0;

  /// Picked on the Workouts or the Routes tab, waiting for the trainer.
  Workout? _workout;
  NamedRoute? _route;
  RaceRules? _race;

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
    _route = null;
    _tab = 0;
  });

  void _ride(NamedRoute route, RaceRules? race) => setState(() {
    _route = route;
    _race = race;
    _workout = null;
    _tab = 0;
  });

  void _forgetPlan() => setState(() {
    _workout = null;
    _route = null;
  });

  Future<void> _openRide(Ride ride) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
          ftp: _library.ftp,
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
                weather: widget.weather,
                library: _library,
                onOpenRide: _openRide,
                workout: _workout,
                route: _route,
                race: _race,
                onPlanOver: _forgetPlan,
                setUp: widget.setUp,
              ),
            ),
            WorkoutsScreen(
              library: _library,
              settings: widget.settings,
              onStart: _start,
            ),
            RoutesScreen(
              drawing: widget.drawing,
              settings: widget.settings,
              routes: widget.routes,
              pickRoute: widget.pickRoute,
              now: widget.trainer.now,
              visible: _tab == 2,
              onStart: _ride,
            ),
            RidesScreen(
              library: _library,
              now: widget.trainer.now,
              onOpen: _openRide,
            ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TvBar(),
            NavigationBar(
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
                NavigationDestination(
                  icon: Icon(Icons.terrain),
                  label: 'Routes',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'History',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
