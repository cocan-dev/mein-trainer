/// Every way of riding, one tap away, with a pretend rider who does just that.
/// Only in the browser preview.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/heart_rate/heart_rate_monitor.dart';
import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_exporter.dart';
import 'package:mein_trainer/rides/ride_store.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/ui/home_screen.dart';
import 'package:mein_trainer/ui/ride_screen.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';
import 'package:mein_trainer/ui/summary_screen.dart';
import 'package:mein_trainer/weather/weather.dart';
import 'package:mein_trainer/workouts/workout.dart';

import 'pretend_trainer.dart';

/// Name, what to look for, the slope of the test road, and the rider.
const _movements = <(String, String, double, Effort)>[
  ('Rolling', 'Flat road, steady pedaling', 0, (watts: 160, rpm: 88, kmh: 30)),
  ('Climbing, seated', '6 % uphill', 6, (watts: 190, rpm: 80, kmh: 15)),
  (
    'Out of the saddle',
    '10 % uphill, slow and hard',
    10,
    (watts: 260, rpm: 58, kmh: 11),
  ),
  ('Sprinting', 'All out on the flat', 0, (watts: 420, rpm: 105, kmh: 46)),
  (
    'Downhill, not pedaling',
    '6 % down, tucked in',
    -6,
    (watts: 0, rpm: 0, kmh: 48),
  ),
];

/// Name, what to look for, and the weather. The test road heads roughly north,
/// so wind from the north meets the rider head on.
final _weathers = <(String, String, Weather)>[
  ('Sunny', 'Tailwind', _sky(0, 19, 18, from: 180)),
  ('Some clouds', 'Side wind from the right', _sky(2, 16, 22, from: 90)),
  ('Cloudy', 'Headwind', _sky(3, 12, 18)),
  ('Rain', 'Headwind, harder to ride', _sky(63, 9, 26)),
  ('Snow', 'Falls slowly, light wind', _sky(73, -2, 9, from: 300)),
  ('Fog', 'No wind', _sky(45, 6, 3)),
  ('Thunderstorm', 'Strong wind and lightning', _sky(95, 15, 38, from: 30)),
  ('Clear night', 'Moon and stars', _sky(0, 11, 8, from: 270, night: true)),
];

Weather _sky(
  int code,
  double temperature,
  double kmh, {
  double from = 0,
  bool night = false,
}) => Weather.coded(
  code,
  temperature: temperature,
  windKmh: kmh,
  windFrom: from,
  night: night,
);

/// Ten kilometres at one slope, winding a little.
NamedRoute _road(String name, double percent) => NamedRoute(
  'test-$percent',
  name,
  RouteTrack(
    place: (lat: 0, lon: 0),
    spacing: 100,
    elevations: [for (var i = 0; i <= 100; i++) 800 + i * percent],
    headings: [for (var i = 0; i <= 100; i++) 0.7 * sin(i / 5)],
  ),
);

/// A flat road that keeps turning, one way and then the other, sharper as it
/// goes on.
NamedRoute _curves() {
  final headings = [0.0];
  for (var i = 1; i <= 800; i++) {
    final at = i * 5.0;
    final sharp = 0.9 + min(at / 1500, 1) * 0.9;
    headings.add(sharp * (1.6 * sin(at * pi / 130)).clamp(-1.0, 1.0));
  }
  return NamedRoute(
    'test-curves',
    'Curves',
    RouteTrack(
      place: (lat: 0, lon: 0),
      spacing: 5,
      elevations: List.filled(headings.length, 300.0),
      headings: headings,
    ),
  );
}

class TestScreen extends StatefulWidget {
  const TestScreen({
    super.key,
    required this.ble,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.routes,
    required this.pickRoute,
  });

  final PretendTrainer ble;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final RouteStore routes;
  final PickRoute pickRoute;

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  late final _trainer = TrainerController(widget.ble);
  late final _heartRate = HeartRateMonitor(widget.ble);

  @override
  void initState() {
    super.initState();
    _heartRate.use(const FoundDevice('strap', 'Polar H10 (pretend)'));
  }

  /// Connects and rides, as the Ride tab would.
  Future<void> _ride({
    NamedRoute? route,
    Workout? workout,
    Effort? effort,
    Weather? weather,
    bool sleepy = false,
  }) async {
    widget.ble.act(effort: effort, sleepy: sleepy);
    await _trainer.connect('preview');
    if (!mounted || _trainer.link.value != LinkState.connected) return;
    final navigator = Navigator.of(context);
    final ride = await navigator.push(
      MaterialPageRoute<Ride>(
        builder: (_) => route != null
            ? RouteRideScreen(
                route: route,
                trainer: _trainer,
                heartRate: _heartRate,
                store: widget.store,
                exporter: widget.exporter,
                settings: widget.settings,
                keepAwake: (_) async {},
                weather: weather == null ? null : (_, _) async => weather,
              )
            : RideScreen(
                trainer: _trainer,
                heartRate: _heartRate,
                store: widget.store,
                exporter: widget.exporter,
                settings: widget.settings,
                keepAwake: (_) async {},
                workout: workout,
              ),
      ),
    );
    if (ride == null || !mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
        ),
      ),
    );
  }

  /// Opens the app as it starts, with a trainer whose first [failures] tries
  /// to connect go wrong.
  Future<void> _troubled(int failures) async {
    widget.ble.act(failures: failures);
    final trainer = TrainerController(widget.ble);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HomeScreen(
          ble: widget.ble,
          trainer: trainer,
          heartRate: _heartRate,
          store: widget.store,
          exporter: widget.exporter,
          settings: widget.settings,
          routes: widget.routes,
          pickRoute: widget.pickRoute,
          keepAwake: (_) async {},
        ),
      ),
    );
    await trainer.disconnect();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test screen')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text(
            'Tap one to ride it with a pretend rider. The ✕ at the top brings '
            'you back here.',
          ),
          _card('Rider movements', [
            for (final (name, about, percent, effort) in _movements)
              _entry(
                name,
                about,
                () => _ride(route: _road(name, percent), effort: effort),
              ),
          ]),
          _card('The line on the road', [
            _entry(
              'Curves',
              'Left and right bends, with riders to pass',
              () => _ride(
                route: _curves(),
                effort: (watts: 280, rpm: 94, kmh: 37),
              ),
            ),
          ]),
          _card('Weather', [
            for (final (name, about, weather) in _weathers)
              _entry(
                name,
                about,
                () => _ride(route: _road(name, 0), weather: weather),
              ),
          ]),
          _card('Connection problems', [
            _entry(
              'First try fails',
              'Tap Connect: the second try works by itself',
              () => _troubled(1),
            ),
            _entry(
              'Cannot connect',
              'Tap Connect: a short message, details folded away',
              () => _troubled(1000),
            ),
          ]),
          _card('Without the power supply', [
            _entry(
              'Trainer switches off',
              'Rides 10 s, sleeps 8 s, then connects again by itself',
              () => _ride(route: _road('Sleepy trainer', 0), sleepy: true),
            ),
          ]),
          _card('Other ways to ride', [
            _entry('Slope ride', 'You set the slope with − and +', _ride),
            _entry(
              'Workout: 30/30s',
              'The trainer sets the power',
              () => _ride(
                workout: workouts.singleWhere((w) => w.name == '30/30s'),
              ),
            ),
            _entry(
              'Fitness test',
              'Ramps up until you stop',
              () => _ride(workout: rampTest),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _card(String title, List<Widget> entries) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ...entries,
      ],
    ),
  );

  Widget _entry(String name, String about, VoidCallback onTap) => ListTile(
    title: Text(name),
    subtitle: Text(about),
    trailing: const Icon(Icons.play_arrow),
    onTap: onTap,
  );
}
