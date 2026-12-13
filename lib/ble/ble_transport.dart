/// What the app needs from Bluetooth. Keeping it this small lets tests run a
/// pretend trainer without any hardware.
library;

import 'dart:typed_data';

class FoundDevice {
  const FoundDevice(this.id, this.name);

  final String id;
  final String name;
}

/// A problem with a message that can be shown to the rider as it is, and the
/// technical side of it, if there is one worth keeping.
class BleProblem implements Exception {
  const BleProblem(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() => message;
}

abstract interface class BleTransport {
  /// Asks for permissions and checks that Bluetooth is on.
  Future<void> prepare();

  /// Smart trainers nearby. Scanning stops when the subscription is cancelled.
  Stream<FoundDevice> scanForTrainers();

  /// Heart rate straps nearby. Both kinds of scan can run at the same time.
  Stream<FoundDevice> scanForHeartRate();

  /// Connects and returns the ids of the services the device offers.
  Future<Set<String>> connect(String deviceId);

  Future<void> disconnect(String deviceId);

  /// Emits false when the device drops the connection.
  Stream<bool> connectionChanges(String deviceId);

  /// Turns on notifications (or indications) and returns the values.
  Future<Stream<Uint8List>> subscribe(
    String deviceId,
    String service,
    String characteristic, {
    bool indications = false,
  });

  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
  );
}
