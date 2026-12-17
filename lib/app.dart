import 'package:material_ui/material_ui.dart';

import 'backup/keeper.dart';
import 'backup/secure_screen.dart';
import 'backup/your_data.dart';
import 'ble/ble_transport.dart';
import 'weather/weather.dart';
import 'heart_rate/heart_rate_monitor.dart';
import 'report/reporter.dart';
import 'rides/ride_exporter.dart';
import 'rides/ride_store.dart';
import 'routes/pick_gpx.dart';
import 'routes/route_store.dart';
import 'settings/settings_store.dart';
import 'settings/sharing.dart';
import 'sound/sound_out.dart';
import 'sound/sound_scope.dart';
import 'trainer/trainer_controller.dart';
import 'ui/home_screen.dart';
import 'ui/setup_screen.dart';
import 'tv/tv_bar.dart';
import 'tv/tv_link.dart';
import 'ui/route_map.dart';

/// How the app looks.
final appTheme = ThemeData(
  fontFamily: 'Outfit',
  // The dusk of the ride screens, for everything around them.
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: const Color(0xff4a2a62),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xff86e3cf),
        onPrimary: const Color(0xff06231d),
        primaryContainer: const Color(0xff3a2f6b),
        onPrimaryContainer: Colors.white,
        secondaryContainer: const Color(0xff3a2f6b),
        onSecondaryContainer: Colors.white,
        surface: const Color(0xff100d24),
        surfaceContainerLowest: const Color(0xff0c091d),
        surfaceContainerLow: const Color(0xff1d1838),
        surfaceContainer: const Color(0xff191433),
        surfaceContainerHigh: const Color(0xff241e45),
        surfaceContainerHighest: const Color(0xff2b2650),
        onSurfaceVariant: const Color(0xffb9b2d0),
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
    this.sound,
    this.reporter,
    this.keeper,
    this.secureScreen = const PlainScreen(),
    this.offerSetup = false,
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

  /// Where the sound of a ride comes out; null where there is none.
  final SoundOut? sound;

  /// Sends problem reports; null where that is not possible.
  final Reporter? reporter;

  /// Saves, restores and wipes the rider's data; null where that is not
  /// possible.
  final DataKeeper? keeper;

  /// How to keep a backup key out of screenshots and other apps.
  final SecureScreen secureScreen;

  /// Whether somebody who has never used the app is walked through setting it
  /// up.
  final bool offerSetup;

  @override
  State<TrainerApp> createState() => _TrainerAppState();
}

class _TrainerAppState extends State<TrainerApp> {
  late final _trainer = TrainerController(widget.ble, now: widget.now);
  late final _heartRate = HeartRateMonitor(widget.ble);

  /// Null until it is known whether this is a new rider.
  late bool? _settingUp = widget.offerSetup ? null : false;
  SetupEnd? _setUp;

  /// Someone who set the app up before it asked what may leave the phone is
  /// asked once.
  bool _askingPrivacy = false;

  late final YourData? _data = switch (widget.keeper) {
    final keeper? => YourData(
      settings: widget.settings,
      keeper: keeper,
      exporter: widget.exporter,
      pick: widget.pickRoute,
      tv: widget.tv,
      secure: widget.secureScreen,
      onReset: _reset,
    ),
    null => null,
  };

  late final SoundCenter? _sound = switch (widget.sound) {
    final out? => SoundCenter(out: out, store: widget.settings),
    null => null,
  };

  /// Counts up whenever the data under the app was replaced or wiped, so that
  /// the screens read it all again.
  int _fresh = 0;

  @override
  void initState() {
    super.initState();
    _data?.load();
    _loadProfile();
    if (widget.offerSetup) _lookForNewRider();
  }

  void _reset() {
    _sound?.reload();
    setState(() {
      _fresh++;
      _setUp = null;
      _askingPrivacy = false;
      _settingUp = widget.offerSetup ? null : false;
    });
    _loadProfile();
    if (widget.offerSetup) _lookForNewRider();
  }

  Future<void> _lookForNewRider() async {
    final isNew = await isNewRider(widget.settings);
    var ask = false;
    if (!isNew && _data != null) {
      try {
        ask = await widget.settings.readSharing() == null;
      } catch (error) {
        debugPrint('Reading what may leave the phone failed: $error');
      }
    }
    if (mounted) {
      setState(() {
        _settingUp = isNew;
        _askingPrivacy = ask;
      });
    }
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
    _data?.dispose();
    _heartRate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    // Without a page to choose on, nothing is held back.
    if (data == null) return _app(const Sharing(weather: true, tv: true));
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) => _app(data.sharing),
    );
  }

  Widget _app(Sharing sharing) {
    final tv = sharing.tv ? widget.tv : null;
    return MaterialApp(
      title: 'Col du Sofa',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      builder: (context, child) => DataScope(
        data: _data,
        child: ReportScope(
          reporter: widget.reporter,
          child: SoundScope(
            center: _sound,
            child: TvScope(
              link: tv,
              child: TvPairingCover(link: tv, child: child!),
            ),
          ),
        ),
      ),
      home: KeyedSubtree(
        key: ValueKey(_fresh),
        child: switch (_settingUp) {
          null => const Scaffold(),
          false when _askingPrivacy => PrivacyScreen(
            settings: widget.settings,
            onDone: () => setState(() => _askingPrivacy = false),
          ),
          true => SetupScreen(
            ble: widget.ble,
            trainer: _trainer,
            heartRate: _heartRate,
            settings: widget.settings,
            onDone: (end) => setState(() {
              _setUp = end;
              _settingUp = false;
            }),
          ),
          false => HomeScreen(
            ble: widget.ble,
            trainer: _trainer,
            heartRate: _heartRate,
            store: widget.store,
            exporter: widget.exporter,
            settings: widget.settings,
            routes: widget.routes,
            pickRoute: widget.pickRoute,
            keepAwake: widget.keepAwake,
            weather: sharing.weather ? widget.weather : null,
            drawing: widget.drawing,
            setUp: _setUp,
          ),
        },
      ),
    );
  }
}
