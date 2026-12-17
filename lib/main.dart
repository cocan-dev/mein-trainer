import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'app.dart';
import 'backup/keeper.dart';
import 'backup/secure_screen.dart';
import 'ble/universal_ble_transport.dart';
import 'drawing/heights.dart';
import 'drawing/place_search.dart';
import 'drawing/road_finder.dart';
import 'rides/phone_ride_exporter.dart';
import 'rides/ride_store.dart';
import 'report/reporter.dart';
import 'routes/pick_gpx.dart';
import 'routes/route_store.dart';
import 'settings/settings_store.dart';
import 'sound/audio_out.dart';
import 'tv/tv_link.dart';
import 'ui/maplibre_route_map.dart';
import 'ui/route_map.dart';
import 'weather/open_meteo.dart';

void main() {
  runApp(
    TrainerApp(
      sound: AudioOut()..prepare(),
      ble: UniversalBleTransport(),
      store: FileRideStore(() async {
        final support = await getApplicationSupportDirectory();
        return Directory('${support.path}/rides');
      }),
      exporter: PhoneRideExporter(),
      settings: FileSettingsStore(getApplicationSupportDirectory),
      routes: FileRouteStore(() async {
        final support = await getApplicationSupportDirectory();
        return Directory('${support.path}/routes');
      }),
      pickRoute: pickGpxFile,
      weather: openMeteo,
      keeper: const FolderKeeper(getApplicationSupportDirectory),
      secureScreen: const PhoneSecureScreen(),
      reporter: const PhoneReporter(),
      offerSetup: true,
      tv: TvLink(
        remembered: () async {
          final file = await _tvFile();
          return await file.exists()
              ? (await file.readAsString()).trim()
              : null;
        },
        remember: (address) async {
          await (await _tvFile()).writeAsString(address, flush: true);
        },
        name: _phoneName,
        keyOf: (tv) async => (await _tvKeys())[tv],
        keep: (tv, key) async => _writeTvKeys({...await _tvKeys(), tv: key}),
        listTvs: () async => (await _tvKeys()).keys.toList(),
        forgetTv: (tv) async => _writeTvKeys({...await _tvKeys()}..remove(tv)),
      ),
      // Route drawing leans on a volunteer-run server, so the version for
      // everybody (`--dart-define=PUBLIC=true`) goes without it.
      drawing: const bool.fromEnvironment('PUBLIC')
          ? null
          : Drawing(
              roads: osrmRoads(),
              heights: openMeteoHeights(),
              search: openMeteoPlaces,
              map: mapLibreMap,
            ),
      keepAwake: (on) => WakelockPlus.toggle(enable: on),
    ),
  );
}

Future<File> _tvFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/tv');

Future<File> _tvKeysFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/tv-keys');

/// The key kept for each TV this phone was paired with, by the TV's id. One
/// line each: the id, a space, the key.
Future<Map<String, String>> _tvKeys() async {
  final file = await _tvKeysFile();
  if (!await file.exists()) return {};
  return {
    for (final line in await file.readAsLines())
      if (line.trim().split(' ') case [final tv, final key]) tv: key,
  };
}

Future<void> _writeTvKeys(Map<String, String> keys) async {
  await (await _tvKeysFile()).writeAsString(
    [for (final MapEntry(:key, :value) in keys.entries) '$key $value']
        .join('\n'),
    flush: true,
  );
}

/// The phone's model, for the TV to say who wants in.
Future<String> _phoneName() async {
  try {
    return (await const PhoneReporter().about()).phone.split(',').first;
  } catch (error) {
    debugPrint('Asking for the name of the phone failed: $error');
    return '';
  }
}
