import 'package:material_ui/material_ui.dart';

import 'ble/ble_transport.dart';
import 'weather/weather.dart';
import 'heart_rate/heart_rate_monitor.dart';
import 'rides/ride_exporter.dart';
import 'rides/ride_store.dart';
import 'routes/pick_gpx.dart';
import 'routes/route_store.dart';
import 'settings/settings_store.dart';
import 'trainer/trainer_controller.dart';
import 'ui/home_screen.dart';
import 'tv/tv_bar.dart';
import 'tv/tv_link.dart';
import 'ui/route_map.dart';

/// How the app looks.
final appTheme = ThemeData(
  fontFamily: 'Outfit',
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.teal,
    brightness: Brightness.dark,
  ),
);

class TrainerApp extends StatefulWidget {
  const TrainerApp({
    super.key,
    required this.ble,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.routes,
    required this.pickRoute,
    required this.keepAwake,
    this.weather,
    this.drawing,
    this.tv,
    this.now = DateTime.now,
  });

  final BleTransport ble;
  final DateTime Function() now;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final RouteStore routes;
  final PickRoute pickRoute;

  /// Stops the screen from turning off during a ride.
  final Future<void> Function(bool) keepAwake;
  final WeatherSource? weather;

  /// What drawing a route on a map needs.
  final Drawing? drawing;

  /// Shows rides on a TV; null where that is not possible.
  final TvLink? tv;

  @override
  State<TrainerApp> createState() => _TrainerAppState();
}

class _TrainerAppState extends State<TrainerApp> {
  late final _trainer = TrainerController(widget.ble, now: widget.now);
  late final _heartRate = HeartRateMonitor(widget.ble);

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.settings.readProfile();
      _trainer.setRiderWeight(profile.weightKg);
    } catch (error) {
      debugPrint('Reading the profile failed: $error');
    }
  }

  @override
  void dispose() {
    _heartRate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mein Trainer',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      builder: (context, child) => TvScope(link: widget.tv, child: child!),
      home: HomeScreen(
        ble: widget.ble,
        trainer: _trainer,
        heartRate: _heartRate,
        store: widget.store,
        exporter: widget.exporter,
        settings: widget.settings,
        routes: widget.routes,
        pickRoute: widget.pickRoute,
        keepAwake: widget.keepAwake,
        weather: widget.weather,
        drawing: widget.drawing,
      ),
    );
  }
}
