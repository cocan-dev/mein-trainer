/// The real app in a browser, with a pretend trainer: for trying out screens
/// without a phone or a bike. Only the routes you add are kept when the page is
/// closed.
///
///     flutter build web -t tool/preview.dart
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/heart_rate/heart_rate.dart';
import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_exporter.dart';
import 'package:mein_trainer/rides/ride_store.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';

/// The size of a Pixel 10 screen in logical pixels.
const _phone = Size(412, 915);

void main() {
  // `?at=5000` begins a route ride 5 km up, to look at the steep parts.
  RouteRideScreen.startAt =
      double.tryParse(Uri.base.queryParameters['at'] ?? '') ?? 0;
  runApp(
    ColoredBox(
      color: const Color(0xff444444),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox.fromSize(
            size: _phone,
            child: ClipRect(
              child: TrainerApp(
                ble: _PretendTrainer(),
                store: _PreviewStore(),
                exporter: _PreviewExporter(),
                settings: _PreviewSettings(),
                routes: _PreviewRoutes(),
                pickRoute: pickGpxFile,
                keepAwake: (_) async {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pedals steadily; a steeper slope means more power, slower legs and less
/// speed.
class _PretendTrainer implements BleTransport {
  final _values = StreamController<Uint8List>.broadcast();
  final _random = Random();
  Timer? _timer;
  double _grade = 0;
  double? _target;
  double _power = 160;
  double _speed = 28;

  @override
  Future<void> prepare() async {}

  @override
  Stream<FoundDevice> scanForTrainers() async* {
    await Future<void>.delayed(const Duration(seconds: 1));
    yield const FoundDevice('preview', 'Tacx Neo 2T (pretend)');
  }

  /// A strap whose heart beats faster the harder the riding gets.
  final _beats = StreamController<Uint8List>.broadcast();
  Timer? _heart;
  double _bpm = 95;

  @override
  Stream<FoundDevice> scanForHeartRate() async* {
    await Future<void>.delayed(const Duration(seconds: 1));
    yield const FoundDevice('strap', 'Polar H10 (pretend)');
  }

  @override
  Future<Set<String>> connect(String deviceId) async {
    if (deviceId == 'strap') {
      _heart = Timer.periodic(const Duration(seconds: 1), (_) {
        _bpm += (70 + _power * 0.4 - _bpm) * 0.1;
        _beats.add(Uint8List.fromList([0x06, _bpm.round()]));
      });
      return {heartRateService};
    }
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    return {fecService};
  }

  @override
  Future<void> disconnect(String deviceId) async =>
      (deviceId == 'strap' ? _heart : _timer)?.cancel();

  @override
  Stream<bool> connectionChanges(String deviceId) => const Stream.empty();

  @override
  Future<Stream<Uint8List>> subscribe(
    String deviceId,
    String service,
    String characteristic, {
    bool indications = false,
  }) async => service == heartRateService ? _beats.stream : _values.stream;

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
  ) async {
    if (value[4] == trackResistancePage) {
      _grade = (value[9] | value[10] << 8) / 100 - 200;
      _target = null;
    } else if (value[4] == targetPowerPage) {
      _target = (value[10] | value[11] << 8) / 4;
    }
  }

  void _tick() {
    _power += ((_target ?? max(80, 160 + _grade * 7)) - _power) * 0.3;
    _speed += (max(6, 28 - _grade * 2.1) - _speed) * 0.2;
    final watts = (_power + _random.nextInt(11) - 5).round();
    // Legs slow down as the road gets steeper.
    final rpm = max(55, 88 - _grade * 2).round() + _random.nextInt(3);
    final millimetresPerSecond = (_speed / 0.0036).round();
    _send([
      generalPage, 25, 0, 0, //
      millimetresPerSecond & 0xff, millimetresPerSecond >> 8, 0xff, 0x30,
    ]);
    _send([trainerPage, 0, rpm, 0, 0, watts & 0xff, watts >> 8, 0x30]);
  }

  void _send(List<int> page) {
    // The same frame as a command, marked as coming from the trainer.
    final message = fecMessage(page);
    message[2] = 0x4e;
    message[12] ^= 0x4f ^ 0x4e;
    _values.add(message);
  }
}

class _PreviewStore implements RideStore {
  /// Made-up rides, so the history has something to show.
  final _rides = <String, List<RideSample>>{
    'steady': _made(days: 1, minutes: 30, watts: (i) => 165 + 25 * sin(i / 90)),
    'intervals': _made(
      days: 3,
      minutes: 62,
      watts: (i) => i % 600 < 300 ? 260 : 130,
    ),
    'climb': _made(days: 6, minutes: 45, watts: (i) => 110 + i / 16),
    'easy': _made(days: 40, minutes: 25, watts: (i) => 135 + 15 * sin(i / 60)),
  };

  static List<RideSample> _made({
    required int days,
    required int minutes,
    required num Function(int second) watts,
  }) {
    final start = DateTime.now().subtract(Duration(days: days, hours: 1));
    return [
      for (var i = 0; i <= minutes * 60; i++)
        RideSample(
          time: start.add(Duration(seconds: i)),
          powerW: watts(i).round(),
          cadenceRpm: 88,
          heartRateBpm: (70 + watts(i) * 0.4).round(),
          speedKmh: 27,
          distanceM: i * 7.5,
          slopePercent: 2,
        ),
    ];
  }

  @override
  Future<void> append(String id, RideSample sample) async {
    if (!_rides.containsKey(id)) _unsaved.add(id);
    (_rides[id] ??= []).add(sample);
  }

  final _unsaved = <String>{};

  @override
  Future<void> save(String id) async => _unsaved.remove(id);

  @override
  Future<List<Ride>> list() async => [
    for (final entry in _rides.entries)
      Ride(entry.key, entry.value, saved: !_unsaved.contains(entry.key)),
  ]..sort((a, b) => b.start.compareTo(a.start));

  @override
  Future<void> delete(String id) async => _rides.remove(id);
}

@JS('localStorage.getItem')
external JSString? _getItem(JSString key);

@JS('localStorage.setItem')
external void _setItem(JSString key, JSString value);

/// The added routes, kept in the browser.
class _PreviewRoutes implements RouteStore {
  static const _key = 'routes';

  late final Map<String, dynamic> _routes = () {
    try {
      final saved = _getItem(_key.toJS)?.toDart;
      if (saved != null) return jsonDecode(saved) as Map<String, dynamic>;
    } catch (error) {
      debugPrint('Reading the saved routes failed: $error');
    }
    return <String, dynamic>{};
  }();

  @override
  Future<List<StoredRoute>> list() async => [
    for (final MapEntry(:key, :value) in _routes.entries)
      (id: key, name: value[0] as String, gpx: value[1] as String),
  ]..sort((a, b) => b.id.compareTo(a.id));

  @override
  Future<void> add(StoredRoute route) async {
    _routes[route.id] = [route.name, route.gpx];
    _keep();
  }

  @override
  Future<void> delete(String id) async {
    _routes.remove(id);
    _keep();
  }

  void _keep() {
    try {
      _setItem(_key.toJS, jsonEncode(_routes).toJS);
    } catch (error) {
      // The browser keeps only a few megabytes; the route stays until reload.
      debugPrint('Keeping the routes failed: $error');
    }
  }
}

/// A browser preview writes no files; the message on screen is the same.
class _PreviewExporter implements RideExporter {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<void> share(String fileName, Uint8List bytes) async {}
}

/// Starts with a made-up FTP, so the effort colors show.
class _PreviewSettings implements SettingsStore {
  int? _ftp = 220;

  @override
  Future<int?> readFtp() async => _ftp;

  @override
  Future<void> writeFtp(int? watts) async => _ftp = watts;

  var _profile = const RiderProfile(weightKg: 75, age: 35);

  @override
  Future<RiderProfile> readProfile() async => _profile;

  @override
  Future<void> writeProfile(RiderProfile profile) async => _profile = profile;

  final _devices = <DeviceRole, FoundDevice?>{};

  @override
  Future<FoundDevice?> readDevice(DeviceRole role) async => _devices[role];

  @override
  Future<void> writeDevice(DeviceRole role, FoundDevice? device) async =>
      _devices[role] = device;

  RiderChoice? rider;

  @override
  Future<RiderChoice?> readRider() async => rider;

  @override
  Future<void> writeRider(RiderChoice choice) async => rider = choice;

  final bests = <String, List<double>>{};

  @override
  Future<List<double>> readBest(String route) async => bests[route] ?? const [];

  @override
  Future<void> writeBest(String route, List<double> splits) async =>
      bests[route] = splits;
}
