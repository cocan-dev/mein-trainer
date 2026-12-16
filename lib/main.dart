import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'app.dart';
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
      reporter: const PhoneReporter(),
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
      ),
      drawing: Drawing(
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
