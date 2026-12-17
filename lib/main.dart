import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'app.dart';
import 'backup/keeper.dart';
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
import 'tv/tv_link.dart';
import 'ui/maplibre_route_map.dart';
import 'ui/route_map.dart';
import 'weather/open_meteo.dart';

void main() {
  runApp(
    TrainerApp(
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
        identity: _identity,
        isPaired: (tv) async => (await _pairedTvs()).contains(tv),
        paired: (tv) async {
          final all = {...await _pairedTvs(), tv};
          await (await _pairedFile()).writeAsString(
            all.join('\n'),
            flush: true,
          );
        },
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

Future<File> _pairedFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/tv-paired');

Future<Set<String>> _pairedTvs() async {
  final file = await _pairedFile();
  return await file.exists() ? (await file.readAsLines()).toSet() : {};
}

/// A key made once and kept, so a TV that has allowed this phone knows it
/// again, and the phone's model for the TV to ask with.
Future<TvIdentity> _identity() async {
  final file = File('${(await getApplicationSupportDirectory()).path}/tv-key');
  var key = await file.exists() ? (await file.readAsString()).trim() : '';
  if (key.length < 32) {
    final random = Random.secure();
    key = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await file.writeAsString(key, flush: true);
  }
  var name = '';
  try {
    name = (await const PhoneReporter().about()).phone.split(',').first;
  } catch (error) {
    debugPrint('Asking for the name of the phone failed: $error');
  }
  return (key: key, name: name);
}
