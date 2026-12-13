import 'dart:async';
import 'dart:typed_data';

import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/ftms/ftms.dart';
import 'package:mein_trainer/heart_rate/heart_rate.dart';

/// A pretend smart trainer that answers like an FTMS device.
class FakeTrainer implements BleTransport {
  final written = <Uint8List>[];
  final _values = <String, StreamController<Uint8List>>{};
  StreamController<bool> _connection = StreamController<bool>.broadcast();

  /// Answers for the next commands, by default every one succeeds.
  final answers = <int>[];
  String? prepareProblem;

  /// Thrown by the next connection attempts.
  Object? connectError;

  /// How many of the next connection attempts fail, and how many were made.
  int connectFailures = 0;
  int connectCalls = 0;

  /// Commands with these op codes get no answer.
  final unanswered = <int>{};
  bool connected = false;

  /// The services the pretend trainer offers.
  Set<String> services = {ftmsService};

  /// Set to hold back the next connection until it completes.
  Completer<void>? connectGate;

  /// A heart rate strap nearby, once set.
  bool strapAround = false;
  bool strapConnected = false;
  int strapConnects = 0;
  StreamController<bool> _strapConnection = StreamController<bool>.broadcast();

  static const strap = FoundDevice('strap', 'HRM 123');

  /// Sends a heart rate measurement.
  void beat(int bpm) => _emit(heartRateChar, Uint8List.fromList([0x06, bpm]));

  void dropStrap() {
    strapConnected = false;
    _strapConnection.add(false);
  }

  /// Set to leave commands unanswered.
  bool silent = false;

  List<double> get sentGrades => [
    for (final command in written)
      if (command.first == Command.simulationOp)
        ByteData.sublistView(command).getInt16(3, Endian.little) / 100,
  ];

  /// Sends an Indoor Bike Data packet with speed, cadence and power.
  void ride({double kmh = 0, int rpm = 0, int watts = 0}) {
    final data = ByteData(8)
      ..setUint16(0, 0x0044, Endian.little)
      ..setUint16(2, (kmh * 100).round(), Endian.little)
      ..setUint16(4, rpm * 2, Endian.little)
      ..setInt16(6, watts, Endian.little);
    _emit(indoorBikeDataChar, data.buffer.asUint8List());
  }

  /// Sends an FE-C data page the way a Tacx trainer does.
  void broadcast(List<int> page) {
    final message = fecMessage(page);
    message[2] = 0x4e;
    message[12] ^= 0x4f ^ 0x4e;
    _emit(fecNotifyChar, message);
  }

  void loseControl() => _emit(machineStatusChar, Uint8List.fromList([0xff]));

  void drop() {
    connected = false;
    _connection.add(false);
  }

  void _emit(String characteristic, Uint8List bytes) =>
      _values[characteristic]?.add(bytes);

  @override
  Future<void> prepare() async {
    if (prepareProblem != null) throw BleProblem(prepareProblem!);
  }

  @override
  Stream<FoundDevice> scanForTrainers() {
    late final StreamController<FoundDevice> found;
    found = StreamController<FoundDevice>(
      onListen: () => found.add(const FoundDevice('neo', 'Tacx Neo 2T 12345')),
      onCancel: () async {},
    );
    return found.stream;
  }

  @override
  Stream<FoundDevice> scanForHeartRate() {
    late final StreamController<FoundDevice> found;
    found = StreamController<FoundDevice>(
      onListen: () {
        if (strapAround) found.add(strap);
      },
      onCancel: () async {},
    );
    return found.stream;
  }

  @override
  Future<Set<String>> connect(String deviceId) async {
    if (deviceId == strap.id) {
      strapConnects++;
      strapConnected = true;
      _strapConnection = StreamController<bool>.broadcast();
      return {heartRateService};
    }
    await connectGate?.future;
    connectCalls++;
    if (connectFailures > 0) {
      connectFailures--;
      throw StateError('error 147');
    }
    if (connectError != null) throw connectError!;
    connected = true;
    _connection = StreamController<bool>.broadcast();
    return services;
  }

  @override
  Future<void> disconnect(String deviceId) async {
    if (deviceId == strap.id) {
      strapConnected = false;
    } else {
      connected = false;
    }
  }

  @override
  Stream<bool> connectionChanges(String deviceId) =>
      deviceId == strap.id ? _strapConnection.stream : _connection.stream;

  @override
  Future<Stream<Uint8List>> subscribe(
    String deviceId,
    String service,
    String characteristic, {
    bool indications = false,
  }) async {
    final controller = StreamController<Uint8List>.broadcast(sync: true);
    _values[characteristic] = controller;
    return controller.stream;
  }

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
  ) async {
    written.add(value);
    if (service != ftmsService) return;
    if (silent || unanswered.contains(value.first)) return;
    final result = answers.isEmpty ? 0x01 : answers.removeAt(0);
    _emit(controlPointChar, Uint8List.fromList([0x80, value.first, result]));
  }
}
