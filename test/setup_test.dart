import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/ui/setup_screen.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_route_store.dart';
import 'memory_settings.dart';

void main() {
  group('a new rider', () {
    test('is somebody the app knows nothing about', () async {
      expect(await isNewRider(MemorySettings()), isTrue);
    });

    test('is not somebody who has been through the setup', () async {
      expect(await isNewRider(MemorySettings()..setupDone = true), isFalse);
    });

    test('is not somebody who updated the app they already use', () async {
      final connected = MemorySettings()
        ..devices[DeviceRole.trainer] = const FoundDevice('1', 'Tacx Neo 2T');
      final weighed = MemorySettings()
        ..profile = const RiderProfile(weightKg: 72);
      expect(await isNewRider(connected), isFalse);
      expect(await isNewRider(weighed), isFalse);
      expect(await isNewRider(MemorySettings(250)), isFalse);
    });
  });

  testWidgets('somebody who already rides goes straight to the app', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final ble = FakeTrainer();
    await tester.pumpWidget(
      TrainerApp(
        ble: ble,
        store: MemoryRideStore(),
        exporter: FakeExporter(),
        settings: MemorySettings(250),
        routes: MemoryRouteStore(),
        pickRoute: () async => null,
        keepAwake: (_) async {},
        offerSetup: true,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Get on and pedal'), findsNothing);
    expect(find.text('Workouts'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
