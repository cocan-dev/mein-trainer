import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'app.dart';
import 'ble/universal_ble_transport.dart';

void main() {
  runApp(
    TrainerApp(
      ble: UniversalBleTransport(),
      keepAwake: (on) => WakelockPlus.toggle(enable: on),
    ),
  );
}
