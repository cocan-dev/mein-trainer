import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';

void main() {
  test('remembers the FTP', () async {
    final directory = await Directory.systemTemp.createTemp('settings');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileSettingsStore(() async => directory);

    expect(await store.readFtp(), isNull);
    await store.writeFtp(230);

    expect(await FileSettingsStore(() async => directory).readFtp(), 230);
  });

  test('remembers and forgets devices', () async {
    final directory = await Directory.systemTemp.createTemp('settings');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileSettingsStore(() async => directory);

    expect(await store.readDevice(DeviceRole.strap), isNull);
    await store.writeDevice(
      DeviceRole.strap,
      const FoundDevice('AA:BB', 'HRM 123'),
    );
    final strap = await store.readDevice(DeviceRole.strap);
    expect((strap!.id, strap.name), ('AA:BB', 'HRM 123'));
    expect(await store.readDevice(DeviceRole.trainer), isNull);

    await store.writeDevice(DeviceRole.strap, null);
    expect(await store.readDevice(DeviceRole.strap), isNull);
  });

  test('remembers the rider profile, whichever parts are known', () async {
    final directory = await Directory.systemTemp.createTemp('settings');
    addTearDown(() => directory.delete(recursive: true));
    final store = FileSettingsStore(() async => directory);

    expect((await store.readProfile()).weightKg, isNull);
    await store.writeProfile(const RiderProfile(age: 40));
    var profile = await store.readProfile();
    expect(
      (profile.weightKg, profile.age, profile.maxHeartRate),
      (null, 40, null),
    );
    expect(profile.zoneMaxHeartRate, 180);

    await store.writeProfile(
      const RiderProfile(
        sex: Sex.male,
        weightKg: 72.5,
        age: 40,
        maxHeartRate: 191,
      ),
    );
    profile = await store.readProfile();
    expect((profile.weightKg, profile.zoneMaxHeartRate), (72.5, 191));
    expect(profile.sex, Sex.male);
  });
}
