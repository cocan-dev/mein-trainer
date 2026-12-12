import 'package:material_ui/material_ui.dart';

import 'ble/ble_transport.dart';
import 'trainer/trainer_controller.dart';
import 'ui/scan_screen.dart';

class TrainerApp extends StatefulWidget {
  const TrainerApp({super.key, required this.ble, required this.keepAwake});

  final BleTransport ble;

  /// Stops the screen from turning off during a ride.
  final Future<void> Function(bool) keepAwake;

  @override
  State<TrainerApp> createState() => _TrainerAppState();
}

class _TrainerAppState extends State<TrainerApp> {
  late final _trainer = TrainerController(widget.ble);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mein Trainer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      home: ScanScreen(
        ble: widget.ble,
        trainer: _trainer,
        keepAwake: widget.keepAwake,
      ),
    );
  }
}
