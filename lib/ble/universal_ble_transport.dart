import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import '../ftms/ftms.dart';
import '../heart_rate/heart_rate.dart';
import 'ble_transport.dart';

/// The phone's real Bluetooth.
class UniversalBleTransport implements BleTransport {
  static const _connectTimeout = Duration(seconds: 15);

  /// Characteristics that only take writes without a response.
  final _unanswered = <String>{};

  /// The radio scans for as long as anybody is listening.
  int _scanners = 0;

  @override
  Future<void> prepare() async {
    try {
      await UniversalBle.requestPermissions();
    } catch (_) {
      throw const BleProblem(
        'Allow Bluetooth (on older Android: location) for this app in the '
        'phone settings.',
      );
    }
    var state = await UniversalBle.getBluetoothAvailabilityState();
    if (state == AvailabilityState.unknown ||
        state == AvailabilityState.resetting) {
      // iOS needs a moment after the permission prompt.
      state = await UniversalBle.availabilityStream
          .firstWhere(
            (s) =>
                s != AvailabilityState.unknown &&
                s != AvailabilityState.resetting,
          )
          .timeout(const Duration(seconds: 3), onTimeout: () => state);
    }
    switch (state) {
      case AvailabilityState.poweredOff:
        throw const BleProblem('Turn Bluetooth on, then search again.');
      case AvailabilityState.unauthorized:
        throw const BleProblem(
          'Allow Bluetooth for this app in the phone settings.',
        );
      case AvailabilityState.unsupported:
        throw const BleProblem('This device has no Bluetooth Low Energy.');
      case AvailabilityState.poweredOn:
      case AvailabilityState.unknown:
      case AvailabilityState.resetting:
        break;
    }
  }

  // Filtered here, not by the radio: not every trainer advertises the fitness
  // machine service.
  @override
  Stream<FoundDevice> scanForTrainers() => _scan(
    'Trainer',
    (device) =>
        device.services.contains(ftmsService) ||
        (device.name ?? '').toLowerCase().startsWith('tacx'),
  );

  @override
  Stream<FoundDevice> scanForHeartRate() => _scan(
    'Heart rate strap',
    (device) => device.services.contains(heartRateService),
  );

  Stream<FoundDevice> _scan(String unnamed, bool Function(BleDevice) wanted) {
    late final StreamController<FoundDevice> found;
    StreamSubscription<BleDevice>? results;
    found = StreamController<FoundDevice>(
      onListen: () async {
        results = UniversalBle.scanStream.listen((device) {
          if (!wanted(device)) return;
          final name = device.name ?? '';
          found.add(
            FoundDevice(device.deviceId, name.isEmpty ? unnamed : name),
          );
        });
        if (++_scanners > 1) return;
        try {
          await UniversalBle.startScan();
        } catch (error) {
          if (!found.isClosed) found.addError(error);
        }
      },
      onCancel: () async {
        await results?.cancel();
        if (--_scanners > 0) return;
        await UniversalBle.stopScan().catchError((_) {});
      },
    );
    return found.stream;
  }

  @override
  Future<Set<String>> connect(String deviceId) async {
    await UniversalBle.connect(deviceId, timeout: _connectTimeout);
    final services = await UniversalBle.discoverServices(deviceId);
    for (final service in services) {
      for (final characteristic in service.characteristics) {
        final can = characteristic.properties;
        if (!can.contains(CharacteristicProperty.write) &&
            can.contains(CharacteristicProperty.writeWithoutResponse)) {
          _unanswered.add(characteristic.uuid);
        }
      }
    }
    return {for (final service in services) service.uuid};
  }

  @override
  Future<void> disconnect(String deviceId) =>
      UniversalBle.disconnect(deviceId, timeout: _connectTimeout);

  @override
  Stream<bool> connectionChanges(String deviceId) =>
      UniversalBle.connectionStream(deviceId);

  @override
  Future<Stream<Uint8List>> subscribe(
    String deviceId,
    String service,
    String characteristic, {
    bool indications = false,
  }) async {
    final values = UniversalBle.characteristicValueStream(
      deviceId,
      characteristic,
      serviceId: service,
    );
    final turnOn = indications
        ? UniversalBle.subscribeIndications
        : UniversalBle.subscribeNotifications;
    await turnOn(deviceId, service, characteristic);
    return values;
  }

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
  ) => UniversalBle.write(
    deviceId,
    service,
    characteristic,
    value,
    withoutResponse: _unanswered.contains(characteristic),
  );
}
