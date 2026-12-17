/// The real app in a browser, with a pretend trainer: for trying out screens
/// without a phone or a bike. Only the routes you add are kept when the page is
/// closed. With `?test` in the address it opens the test screen instead, with
/// every way of riding one tap away. With `?tv` the TV app runs beside the
/// phone and is told everything a real TV would be told.
///
/// `?new` starts as somebody who has never used the app, `?pair` puts a TV
/// beside the phone that does not know it yet, and `?public` is the version
/// for everybody, without route drawing.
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
import 'package:mein_trainer/backup/backup.dart';
import 'package:mein_trainer/backup/keeper.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/drawing/heights.dart';
import 'package:mein_trainer/drawing/place_search.dart';
import 'package:mein_trainer/drawing/road_finder.dart';
import 'package:mein_trainer/report/reporter.dart';
import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_exporter.dart';
import 'package:mein_trainer/rides/ride_store.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/settings/sharing.dart';
import 'package:mein_trainer/sound/audio_out.dart';
import 'package:mein_trainer/sound/sound_scope.dart';
import 'package:mein_trainer/sound/sound_settings.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/tv/tv_secret.dart';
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
  bool asked(String name) => Uri.base.queryParameters.containsKey(name);
  final settings = _PreviewSettings(newRider: asked('new'));
  final mirror = asked('tv') || asked('pair')
      ? _MirrorTv(asks: asked('pair'))
      : null;
  final reporter = _PreviewReporter();
  // The browser starts the sound at the first click, as it must.
  final sound = AudioOut()..prepare();
  final center = SoundCenter(out: sound, store: settings);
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
              builder: (_, child) => SoundScope(
                center: center,
                child: TvScope(link: mirror, child: child!),
              ),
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
              sound: sound,
              ble: trainer,
              store: store,
              exporter: exporter,
              settings: settings,
              routes: _PreviewRoutes(),
              pickRoute: pickGpxFile,
              keepAwake: (_) async {},
              weather: openMeteo,
              keeper: _PreviewKeeper(),
              reporter: reporter,
              offerSetup: true,
              tv: mirror ?? _PretendTv(),
              drawing: asked('public')
                  ? null
                  : Drawing(
                      roads: osrmRoads(),
                      heights: openMeteoHeights(),
                      search: openMeteoPlaces,
                      map: mapLibreMap,
                    ),
            ),
    ),
  );
  runApp(
    _WithEmail(
      reporter: reporter,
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
                            connected: mirror.connected,
                            pairing: mirror.pairing,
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

/// There is no email app to open here, so the email is shown instead.
class _PreviewReporter implements Reporter {
  final written = ValueNotifier<String?>(null);

  @override
  Future<AppInfo> about() async =>
      (phone: 'Google Pixel 10, Android 16', version: '1.1.0');

  @override
  Future<bool> email({
    required String to,
    required String subject,
    required String body,
  }) async {
    written.value = 'Subject: $subject\n\n$body';
    return true;
  }
}

class _WithEmail extends StatelessWidget {
  const _WithEmail({required this.reporter, required this.child});

  final _PreviewReporter reporter;
  final Widget child;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xff444444),
      child: ValueListenableBuilder(
        valueListenable: reporter.written,
        child: child,
        builder: (context, email, child) => Stack(
          fit: StackFit.expand,
          children: [
            child!,
            if (email != null)
              GestureDetector(
                onTap: () => reporter.written.value = null,
                child: ColoredBox(
                  color: const Color(0xaa000000),
                  child: Center(
                    child: Container(
                      width: 340,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: const Color(0xffffffff),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        'On a phone, the email app opens with this:\n\n'
                        '$email\n\n(tap to close)',
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 15,
                          height: 1.4,
                          color: Color(0xff1d1838),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// A TV in the same page. Messages go through the same words as on the wire.
class _MirrorTv extends TvLink {
  _MirrorTv({required this.asks}) : super.offline() {
    status.value = asks ? TvStatus.off : TvStatus.connected;
  }

  /// Whether the TV has yet to be told that this phone may come in.
  bool asks;
  late final connected = ValueNotifier(!asks);
  final pairing = ValueNotifier<TvPairing?>(null);
  int _wrong = 0;
  TvHomeNow? _last;

  final _messages = StreamController<TvMessage>.broadcast();
  bool _riding = false;

  Stream<TvMessage> get messages => _messages.stream;

  void _say(TvMessage message) {
    final heard = TvMessage.fromJson(jsonDecode(jsonEncode(message.toJson())));
    if (heard != null) _messages.add(heard);
  }

  @override
  Future<void> show({String? at}) async {
    if (!asks) {
      status.value = TvStatus.connected;
      return;
    }
    _wrong = 0;
    triesLeft.value = 3;
    status.value = TvStatus.needsCode;
    pairing.value = TvPairing(
      name: 'Pixel 10',
      code: showCode(_code),
      cancel: () {
        pairing.value = null;
        status.value = TvStatus.refused;
      },
    );
  }

  static const _code = 'K7QM2XD4PW9R';

  @override
  Future<CodeResult> tryCode(String text) async {
    final typed = readCode(text);
    if (typed == null) return CodeResult.notACode;
    if (typed != _code) {
      triesLeft.value = 2 - _wrong;
      if (++_wrong < 3) return CodeResult.wrong;
      _wrong = 0;
      triesLeft.value = 3;
      return CodeResult.newCode;
    }
    pairing.value = null;
    status.value = TvStatus.connected;
    asks = false;
    connected.value = true;
    if (_last case final home?) _say(home);
    return CodeResult.fits;
  }

  @override
  void stop() {
    if (!asks) return;
    pairing.value = null;
    status.value = TvStatus.off;
  }

  @override
  void home(TvHomeNow now) {
    _last = now;
    if (!asks) _say(now);
  }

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

/// A browser keeps no files, so a backup here is a few words and "restoring"
/// reads them back.
class _PreviewKeeper implements DataKeeper {
  @override
  Future<List<int>> pack() async => utf8.encode('preview backup');

  @override
  Contents look(List<int> bytes) {
    if (utf8.decode(bytes, allowMalformed: true) != 'preview backup') {
      throw const NotABackup();
    }
    return (rides: 12, routes: 2);
  }

  @override
  Future<void> restore(List<int> bytes) async {}

  @override
  Future<void> erase() async {}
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
  _PreviewSettings({required bool newRider})
    : _setupDone = !newRider,
      _ftp = newRider ? null : 220,
      _profile = newRider
          ? const RiderProfile()
          : const RiderProfile(weightKg: 75, age: 35);

  bool _setupDone;

  @override
  Future<bool> readSetupDone() async => _setupDone;

  @override
  Future<void> writeSetupDone() async => _setupDone = true;

  int? _ftp;

  @override
  Future<int?> readFtp() async => _ftp;

  @override
  Future<void> writeFtp(int? watts) async => _ftp = watts;

  RiderProfile _profile;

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

  SoundSettings _sound = const SoundSettings();

  @override
  Future<SoundSettings> readSound() async => _sound;

  @override
  Future<void> writeSound(SoundSettings sound) async => _sound = sound;

  RiderChoice? rider;

  @override
  Future<RiderChoice?> readRider() async => rider;

  @override
  Future<void> writeRider(RiderChoice choice) async => rider = choice;

  Sharing? _sharing;

  @override
  Future<Sharing?> readSharing() async => _sharing;

  @override
  Future<void> writeSharing(Sharing sharing) async => _sharing = sharing;

  final bests = <String, List<double>>{};

  @override
  Future<List<double>> readBest(String route) async => bests[route] ?? const [];

  @override
  Future<void> writeBest(String route, List<double> splits) async =>
      bests[route] = splits;
}

/// A browser cannot reach a TV, so the button only acts as if it had.
class _PretendTv extends TvLink {
  _PretendTv() : super.offline();

  @override
  Future<void> show({String? at}) async {
    status.value = TvStatus.looking;
    await Future<void>.delayed(const Duration(seconds: 2));
    if (status.value == TvStatus.looking) status.value = TvStatus.connected;
  }
}
