import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/settings/rider_choice.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/settings/sharing.dart';
import 'package:mein_trainer/ui/setup_screen.dart';
import 'package:mein_trainer/ui/weight_ruler.dart';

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

  test('the rider on the road takes the sex of the profile', () async {
    final settings = MemorySettings()
      ..rider = const RiderChoice('w-sprinter', 0xff123456);
    await settings.saveProfile(const RiderProfile(sex: Sex.male));
    expect(settings.rider!.look, 'm-sprinter');
    expect(settings.rider!.jersey, 0xff123456);
    await settings.saveProfile(const RiderProfile(weightKg: 80));
    expect(settings.rider!.look, 'm-sprinter');
  });

  testWidgets('a new rider slides to their weight and picks their sex', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ble = FakeTrainer()..services = {fecService};
    final settings = MemorySettings();
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.pumpWidget(
      TrainerApp(
        ble: ble,
        store: MemoryRideStore(),
        exporter: FakeExporter(),
        settings: settings,
        routes: MemoryRouteStore(),
        pickRoute: () async => null,
        keepAwake: (_) async {},
        offerSetup: true,
      ),
    );
    await settle();
    await tester.tap(find.text('Tacx Neo 2T 12345'));
    await settle();
    expect(find.text('About you'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.remove), findsNothing);

    await tester.tap(find.text('Male'));
    // Slowly, so that it is a slide and not a flick.
    await tester.timedDrag(
      find.byType(WeightRuler),
      const Offset(-120, 0),
      const Duration(seconds: 3),
    );
    await settle();
    await tester.tap(find.text('Next'));
    await settle();

    // What may leave the phone is asked one thing at a time, and starts off.
    expect(find.text('Show the weather on your routes?'), findsOneWidget);
    expect(find.text('3 OF 5'), findsOneWidget);
    await tester.tap(find.text('Yes, show the weather'));
    await settle();
    expect(find.text('Show your rides on your TV?'), findsOneWidget);
    await tester.tap(find.text('No, thanks'));
    await settle();
    expect(settings.sharing, const Sharing(weather: true));

    expect(find.text('You’re ready'), findsOneWidget);
    expect(settings.profile.sex, Sex.male);
    expect(settings.profile.weightKg, closeTo(85, 2));
    expect(settings.rider!.look, 'm-climber');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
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
