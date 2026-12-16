/// The real app in a browser, with a pretend trainer: for trying out screens
/// without a phone or a bike. Only the routes you add are kept when the page is
/// closed. With `?test` in the address it opens the test screen instead, with
/// every way of riding one tap away. With `?tv` the TV app runs beside the
/// phone and is told everything a real TV would be told.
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
import 'package:mein_trainer/drawing/heights.dart';
import 'package:mein_trainer/drawing/place_search.dart';
import 'package:mein_trainer/drawing/road_finder.dart';
import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_exporter.dart';
import 'package:mein_trainer/rides/ride_store.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/ui/maplibre_route_map.dart';
import 'package:mein_trainer/ui/route_map.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';
import 'package:mein_trainer/weather/open_meteo.dart';

import 'pretend_trainer.dart';
import 'test_screen.dart';

/// The size of a Pixel 10 screen in logical pixels.
const _phone = Size(412, 915);

void main() {
  // `?at=5000` begins a route ride 5 km up, to look at the steep parts.
  RouteRideScreen.startAt =
      double.tryParse(Uri.base.queryParameters['at'] ?? '') ?? 0;
  final trainer = PretendTrainer();
  final store = _PreviewStore();
  final exporter = _PreviewExporter();
  final settings = _PreviewSettings();
  final mirror = Uri.base.queryParameters.containsKey('tv')
      ? _MirrorTv()
      : null;
  // `?side` lays the phone on its side.
  final phone = SizedBox.fromSize(
    size: Uri.base.queryParameters.containsKey('side')
        ? _phone.flipped
        : _phone,
    child: ClipRect(
      child: Uri.base.queryParameters.containsKey('test')
          ? MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme,
              builder: (_, child) => TvScope(link: mirror, child: child!),
              home: TestScreen(
                ble: trainer,
                store: store,
                exporter: exporter,
                settings: settings,
                routes: _PreviewRoutes(),
                pickRoute: pickGpxFile,
              ),
            )
          : TrainerApp(
              ble: trainer,
              store: store,
              exporter: exporter,
              settings: settings,
              routes: _PreviewRoutes(),
              pickRoute: pickGpxFile,
              keepAwake: (_) async {},
              weather: openMeteo,
              tv: mirror ?? _PretendTv(),
              drawing: Drawing(
                roads: osrmRoads(),
                heights: openMeteoHeights(),
                search: openMeteoPlaces,
                map: mapLibreMap,
              ),
            ),
    ),
  );
  runApp(
    ColoredBox(
      color: const Color(0xff444444),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: mirror == null
              ? phone
              : Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 28,
                    children: [
                      phone,
                      SizedBox(
                        width: 1180,
                        height: 1180 * 9 / 16,
                        child: ClipRect(
                          child: TvApp(
                            messages: mirror.messages,
                            connected: ValueNotifier(true),
                            keepAwake: (_) async {},
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );
}

/// A TV in the same page. Messages go through the same words as on the wire.
class _MirrorTv extends TvLink {
  _MirrorTv()
    : super(
        remembered: () async => null,
        remember: (_) async {},
        identity: () async => (key: '', name: ''),
      ) {
    status.value = TvStatus.connected;
  }

  final _messages = StreamController<TvMessage>.broadcast();
  bool _riding = false;

  Stream<TvMessage> get messages => _messages.stream;

  void _say(TvMessage message) {
    final heard = TvMessage.fromJson(jsonDecode(jsonEncode(message.toJson())));
    if (heard != null) _messages.add(heard);
  }

  @override
  Future<void> show({String? at}) async => status.value = TvStatus.connected;

  @override
  void stop() {}

  @override
  void home(TvHomeNow now) => _say(now);

  @override
  void startRide(TvRideStart ride) {
    _riding = true;
    _say(ride);
  }

  @override
  void update(TvRideNow now) => _say(now);

  @override
  void endRide([TvRideEnd end = const TvRideEnd()]) {
    if (!_riding) return;
    _riding = false;
    _say(end);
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

  final _labels = <String, RideLabel>{
    'steady': (kind: RideKind.free, name: 'Free ride'),
    'intervals': (kind: RideKind.workout, name: 'VO2 max'),
    'climb': (kind: RideKind.route, name: 'Milan–San Remo finale'),
  };

  @override
  Future<void> label(String id, RideLabel label) async => _labels[id] = label;

  @override
  Future<void> save(String id) async => _unsaved.remove(id);

  @override
  Future<List<Ride>> list() async => [
    for (final entry in _rides.entries)
      Ride(
        entry.key,
        entry.value,
        saved: !_unsaved.contains(entry.key),
        label: _labels[entry.key],
      ),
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

/// A browser cannot reach a TV, so the button only acts as if it had.
class _PretendTv extends TvLink {
  _PretendTv()
    : super(
        remembered: () async => null,
        remember: (_) async {},
        identity: () async => (key: '', name: ''),
      );

  @override
  Future<void> show({String? at}) async {
    status.value = TvStatus.looking;
    await Future<void>.delayed(const Duration(seconds: 2));
    if (status.value == TvStatus.looking) status.value = TvStatus.connected;
  }
}
