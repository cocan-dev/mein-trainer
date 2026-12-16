import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/ui/ride_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/routes/route_store.dart';
import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/weather/weather.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_route_store.dart';
import 'memory_settings.dart';
import 'ride_samples.dart';
import 'road.dart';

/// A TV link that only writes down what it is told.
class _TvNotes extends TvLink {
  _TvNotes()
    : super(
        remembered: () async => null,
        remember: (_) async {},
        identity: () async => (key: '', name: ''),
        isPaired: (_) async => false,
        paired: (_) async {},
      );

  final told = <TvMessage>[];

  @override
  Future<void> show({String? at}) async => status.value = TvStatus.connected;

  @override
  void startRide(TvRideStart ride) => told.add(ride);

  @override
  void update(TvRideNow now) => told.add(now);

  @override
  void home(TvHomeNow now) {
    if (told.whereType<TvHomeNow>().lastOrNull != now) told.add(now);
  }

  @override
  void endRide([TvRideEnd end = const TvRideEnd()]) => told.add(end);
}

TrainerApp app(
  FakeTrainer fake, {
  MemoryRideStore? store,
  FakeExporter? exporter,
  Future<void> Function(bool)? keepAwake,
  DateTime Function()? now,
  MemorySettings? settings,
  RouteStore? routes,
  PickRoute? pickRoute,
  WeatherSource? weather,
  TvLink? tv,
}) => TrainerApp(
  tv: tv,
  weather: weather,
  ble: fake,
  store: store ?? MemoryRideStore(),
  exporter: exporter ?? FakeExporter(),
  keepAwake: keepAwake ?? (_) async {},
  now: now ?? DateTime.now,
  settings: settings ?? MemorySettings(),
  routes: routes ?? MemoryRouteStore(),
  pickRoute: pickRoute ?? () async => null,
);

void main() {
  // With animations off the road stands still, so the screen can settle.
  setUp(() {
    final device =
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(device.clearAccessibilityFeaturesTestValue);
  });

  testWidgets('connect, ride, change slope and end the ride', (tester) async {
    final fake = FakeTrainer();
    final awake = <bool>[];
    await tester.pumpWidget(app(fake, keepAwake: (on) async => awake.add(on)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    // Connected, and waiting to be asked.
    expect(fake.connected, isTrue);
    expect(find.text('Slope ride'), findsNothing);
    await tester.tap(find.text('Start free ride'));
    await tester.pumpAndSettle();
    expect(find.text('Slope ride'), findsOneWidget);

    fake.ride(kmh: 27.5, rpm: 88, watts: 231);
    await tester.pump();
    expect(find.text('231'), findsOneWidget);
    expect(find.text('88'), findsOneWidget);
    expect(find.text('27.5'), findsOneWidget);

    await tester.tap(find.byTooltip('Steeper'));
    await tester.pumpAndSettle();
    expect(find.text('0.5 %'), findsOneWidget);
    expect(fake.sentGrades.last, 0.5);

    // Silence from the trainer blanks the live numbers.
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('231'), findsNothing);

    await tester.tap(find.byTooltip('End ride'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't save (deletes the ride)"));
    await tester.pumpAndSettle();

    // Not saved, so there is no summary.
    expect(find.text('Mein Trainer'), findsOneWidget);
    expect(fake.connected, isFalse);
    expect(awake, [true, false]);
  });

  for (final size in const [Size(360, 640), Size(800, 360), Size(1024, 1366)]) {
    testWidgets('ride screen fits $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(FakeTrainer()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Start free ride'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start free ride'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Steeper'), findsOneWidget);
    });
  }

  Future<void> connect(WidgetTester tester, Widget trainerApp) async {
    await tester.pumpWidget(trainerApp);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    // A picked workout or route has started by itself; a free ride waits.
    final start = find.text('Start free ride');
    if (start.evaluate().isNotEmpty) {
      await tester.tap(start);
      await tester.pumpAndSettle();
    }
  }

  Future<void> pedal(WidgetTester tester, FakeTrainer fake) async {
    for (var i = 0; i < 3; i++) {
      fake.ride(kmh: 30, rpm: 90, watts: 210);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the slope is set by holding, dragging and the road sign', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeTrainer();
    await connect(tester, app(fake));

    final hold = await tester.startGesture(
      tester.getCenter(find.byTooltip('Steeper')),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await hold.up();
    await tester.pumpAndSettle();
    expect(fake.sentGrades.last, greaterThan(1));

    await tap(tester, find.byTooltip('Flat road'));
    expect(find.text('0.0 %'), findsOneWidget);

    await tester.dragFrom(const Offset(80, 660), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(fake.sentGrades.last, greaterThan(3));
  });

  testWidgets('a ride records itself; save it and export it', (tester) async {
    final fake = FakeTrainer();
    final store = MemoryRideStore();
    final exporter = FakeExporter();
    await connect(
      tester,
      app(
        fake,
        store: store,
        exporter: exporter,
        now: tester.binding.clock.now,
      ),
    );
    expect(find.byTooltip('Record'), findsNothing);

    await pedal(tester, fake);
    expect(store.samples, isNotEmpty);
    await tap(tester, find.byTooltip('Pause'));
    expect(find.textContaining('Paused'), findsOneWidget);
    await tap(tester, find.text('Resume'));
    expect(find.byIcon(Icons.fiber_manual_record), findsOneWidget);
    await tap(tester, find.byTooltip('Pause'));
    await tap(tester, find.text('End ride'));

    expect(find.text('Save this ride?'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Save ride'));
    expect(store.unsaved, isEmpty);
    expect(fake.connected, isFalse);

    expect(find.text('Free ride'), findsOneWidget);
    // The average, large, and the highest.
    expect(find.text('210'), findsOneWidget);
    expect(find.text('210 W'), findsOneWidget);
    await tap(tester, find.text('Save for Strava or Garmin'));
    expect(exporter.saved.single, endsWith('.fit'));
    // Lets the last values go stale, which ends their timer.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('effort colors appear once the FTP is entered', (tester) async {
    final fake = FakeTrainer();
    final settings = MemorySettings();
    await connect(tester, app(fake, settings: settings));
    await pedal(tester, fake);
    expect(find.text('watts'), findsOneWidget);

    await tap(tester, find.text('Set your FTP for effort colors'));
    await tester.enterText(find.byType(TextField), '7');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a number from 50 to 600.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '300');
    await tap(tester, find.text('Save'));

    expect(settings.ftp, 300);
    // 210 W of 300 W.
    expect(find.text('watts · endurance'), findsOneWidget);
    // Lets the last values go stale, which ends their timer.
    await tester.pump(const Duration(seconds: 4));
  });

  for (final (name, size) in [
    ('an upright phone', const Size(412, 915)),
    ('a small upright phone', const Size(360, 640)),
    ('a phone on its side', const Size(915, 412)),
  ]) {
    testWidgets('the ride screen fits $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = FakeTrainer()..strapAround = true;
      // An overflow anywhere fails the test.
      await connect(
        tester,
        app(
          fake,
          settings: MemorySettings(200)
            ..devices[DeviceRole.strap] = FakeTrainer.strap
            ..profile = const RiderProfile(age: 40),
          now: tester.binding.clock.now,
        ),
      );
      await pedal(tester, fake);
      await tap(tester, find.byTooltip('Pause'));
      expect(find.text('End ride'), findsOneWidget);
      // Lets the trainer's values go stale, which ends its timer.
      await tester.pump(const Duration(seconds: 4));
    });
  }

  testWidgets('a trainer that drops is found again by itself', (tester) async {
    final fake = FakeTrainer();
    await connect(tester, app(fake, now: tester.binding.clock.now));
    await pedal(tester, fake);

    fake.drop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('connects again by itself'), findsOneWidget);
    expect(find.text('Reconnect'), findsNothing);

    await tester.pump(TrainerController.retryAfter);
    await tester.pumpAndSettle();
    expect(fake.connected, isTrue);
    expect(find.textContaining('connects again by itself'), findsNothing);
    // Lets the last values go stale, which ends their timer.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a ride not to be saved is thrown away', (tester) async {
    final fake = FakeTrainer();
    final store = MemoryRideStore();
    await connect(
      tester,
      app(fake, store: store, now: tester.binding.clock.now),
    );
    await pedal(tester, fake);
    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.text('Keep riding'));
    expect(fake.connected, isTrue);
    expect(store.samples, isNotEmpty);

    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.text("Don't save (deletes the ride)"));
    expect(store.samples, isEmpty);
    expect(find.text('Mein Trainer'), findsOneWidget);
    // Lets the last values go stale, which ends their timer.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('past rides can be opened and deleted', (tester) async {
    final store = MemoryRideStore();
    for (var i = 0; i <= 70; i++) {
      await store.append('a', sample(i));
    }
    await store.save('a');
    await tester.pumpWidget(app(FakeTrainer(), store: store));
    await tester.pumpAndSettle();

    await tap(tester, find.text('History'));
    // A ride from before rides had names.
    await tap(tester, find.byType(RideCard));
    await tap(tester, find.byTooltip('Delete ride'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));

    expect(store.samples, isEmpty);
    expect(find.text('No rides yet.'), findsOneWidget);
  });

  testWidgets('an interrupted recording can still be saved', (tester) async {
    final store = MemoryRideStore();
    await store.append('a', sample(0));
    await store.append('a', sample(1));
    await tester.pumpWidget(app(FakeTrainer(), store: store));
    await tester.pumpAndSettle();

    await tap(tester, find.text('History'));
    await tap(tester, find.textContaining('Not saved'));
    // Only looking must not throw it away.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.textContaining('Not saved'));
    await tap(tester, find.text('Save ride'));

    expect(store.unsaved, isEmpty);
  });

  testWidgets('history is grouped by month under friendly days', (
    tester,
  ) async {
    final store = MemoryRideStore();
    Future<void> add(String id, int daysAgo) async {
      final at = -daysAgo * 24 * 60 * 60;
      await store.append(id, sample(at, meters: 0));
      await store.append(id, sample(at + 1, meters: 10));
      await store.save(id);
    }

    await add('a', 0);
    await add('b', 1);
    await add('c', 40);
    await tester.pumpWidget(
      app(FakeTrainer(), store: store, now: () => rideStart.toLocal()),
    );
    await tester.pumpAndSettle();

    // The newest ride is offered on the Ride tab.
    expect(find.text('Last ride · Today'), findsOneWidget);
    await tap(tester, find.text('History'));

    expect(find.textContaining('December · 2 rides'), findsOneWidget);
    expect(find.textContaining('November · 1 ride'), findsOneWidget);
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(find.textContaining('Yesterday, '), findsOneWidget);

    // Back leaves the History tab, not the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Last ride · Today'), findsOneWidget);
  });

  testWidgets('connects to the remembered trainer once, by itself', (
    tester,
  ) async {
    final fake = FakeTrainer();
    final settings = MemorySettings()
      ..devices[DeviceRole.trainer] = const FoundDevice('neo', 'Tacx');
    await tester.pumpWidget(app(fake, settings: settings));
    await tester.pumpAndSettle();
    expect(fake.connected, isTrue);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Slope ride'), findsNothing);

    await tap(tester, find.text('Start free ride'));
    expect(find.text('Slope ride'), findsOneWidget);

    // Ending the ride must not connect again by itself.
    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.widgetWithText(FilledButton, 'End ride'));

    expect(find.text('Connect'), findsOneWidget);
    expect(fake.connected, isFalse);
  });

  testWidgets('a route picked while connected starts right away', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeTrainer();
    final routes = MemoryRouteStore();
    await routes.add((id: 'own-1', name: 'North', gpx: road([(3000, 2)])));
    await tester.pumpWidget(app(fake, routes: routes));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Connect'));
    expect(find.text('Start free ride'), findsOneWidget);

    await tap(tester, find.text('Routes'));
    await tap(tester, find.text('North'));
    // Looking at a route does not start it.
    expect(find.byTooltip('Pause'), findsNothing);
    await tap(tester, find.text('Start ride'));

    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.text('3.0 km'), findsOneWidget);
  });

  testWidgets('a route ride is told to the TV, and so is its end', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeTrainer();
    final tv = _TvNotes();
    final routes = MemoryRouteStore();
    await routes.add((id: 'own-1', name: 'North', gpx: road([(3000, 2)])));
    await tester.pumpWidget(app(fake, routes: routes, tv: tv));
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Show on TV'));
    expect(find.text('Showing on your TV'), findsOneWidget);

    await tap(tester, find.text('Connect'));
    await tap(tester, find.text('Routes'));
    await tap(tester, find.text('North'));
    await tap(tester, find.text('Start ride'));
    expect(tv.told.whereType<TvRideStart>().single.name, 'North');

    fake.ride(kmh: 30, rpm: 90, watts: 210);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tv.told.whereType<TvRideNow>().last.watts, 210);

    await pedal(tester, fake);
    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.text("Don't save (deletes the ride)"));
    expect(tv.told.last, isA<TvRideEnd>());
  });

  testWidgets('the TV is told when the trainer is found and connected', (
    tester,
  ) async {
    final tv = _TvNotes();
    await connect(tester, app(FakeTrainer(), tv: tv));
    expect(
      tv.told.whereType<TvHomeNow>().first.trainer,
      isNot(TvTrainer.connected),
    );
    expect(
      tv.told.whereType<TvHomeNow>().map((home) => home.trainer),
      contains(TvTrainer.connected),
    );
  });

  testWidgets('a free ride is told to the TV, with its summary once saved', (
    tester,
  ) async {
    final fake = FakeTrainer();
    final tv = _TvNotes();
    await connect(tester, app(fake, tv: tv));
    expect(tv.told.whereType<TvRideStart>().single.name, 'Free ride');

    fake.ride(kmh: 30, rpm: 90, watts: 210);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tv.told.whereType<TvRideNow>().last.watts, 210);

    await pedal(tester, fake);
    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.text('Save ride'));
    final ended = tv.told.whereType<TvRideEnd>().first;
    expect(ended.summary.map((row) => row.$1), contains('Moving time'));
  });

  testWidgets('a trainer lost before the ride is waited for', (tester) async {
    final fake = FakeTrainer();
    await tester.pumpWidget(app(fake));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Connect'));

    fake.connectError = StateError('asleep');
    fake.drop();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Trainer lost'), findsOneWidget);
    final start = find.widgetWithText(FilledButton, 'Start free ride');
    expect(tester.widget<FilledButton>(start).onPressed, isNull);

    fake.connectError = null;
    await tester.pump(TrainerController.retryAfter * 2);
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
    expect(find.text('Slope ride'), findsNothing);

    await tap(tester, find.text('Disconnect'));
    expect(fake.connected, isFalse);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('the trainer is told the saved weight', (tester) async {
    final fake = FakeTrainer()..services = {fecService};
    final settings = MemorySettings()
      ..profile = const RiderProfile(weightKg: 82);
    await connect(tester, app(fake, settings: settings));

    expect(fake.written, contains(equals(userConfiguration(riderKg: 82))));
  });

  testWidgets('the profile is entered on the Ride tab', (tester) async {
    final fake = FakeTrainer()..services = {fecService};
    final settings = MemorySettings(250);
    await tester.pumpWidget(app(fake, settings: settings));
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('FTP 250'));
    Finder field(String label) => find.widgetWithText(TextField, label);
    await tester.enterText(field('Weight'), '7');
    await tester.enterText(field('Age'), '40');
    await tester.enterText(field('FTP'), '');
    await tap(tester, find.text('Save'));
    expect(find.text('30 to 200'), findsOneWidget);
    expect(settings.profile.age, isNull);

    await tester.enterText(field('Weight'), '72,5');
    await tap(tester, find.text('Save'));
    expect(settings.profile.weightKg, 72.5);
    expect(settings.profile.zoneMaxHeartRate, 180);
    expect(settings.ftp, isNull);
    expect(find.text('72.5 kg · 40 yr'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Connect'));
    expect(fake.written, contains(equals(userConfiguration(riderKg: 72.5))));
  });

  testWidgets('only riders of the sex in the profile are offered', (
    tester,
  ) async {
    final settings = MemorySettings(250);
    await tester.pumpWidget(app(FakeTrainer(), settings: settings));
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('FTP 250'));
    await tap(tester, find.text('Male'));
    await tap(tester, find.text('Save'));
    expect(settings.profile.sex, Sex.male);
    expect(settings.rider!.look, 'm-climber');
    expect(find.textContaining('Climber, man'), findsOneWidget);

    await tap(tester, find.text('Your rider'));
    expect(find.byKey(const ValueKey('m-sprinter')), findsOneWidget);
    expect(find.byKey(const ValueKey('w-sprinter')), findsNothing);
  });

  testWidgets('the heart rate zone shows while riding', (tester) async {
    final fake = FakeTrainer()..strapAround = true;
    final settings = MemorySettings()
      ..devices[DeviceRole.strap] = FakeTrainer.strap
      ..profile = const RiderProfile(maxHeartRate: 190);
    await connect(tester, app(fake, settings: settings));

    fake.beat(140); // 74 % of 190
    await tester.pump();
    expect(find.text('moderate'), findsOneWidget);
    // Lets the reading go stale, which ends its timer.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('moderate'), findsNothing);
  });

  /// Picks a workout and starts it, which connects by itself.
  Future<void> startWorkout(
    WidgetTester tester,
    Widget trainerApp,
    String name,
  ) async {
    await tester.pumpWidget(trainerApp);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Workouts'));
    await tester.scrollUntilVisible(
      find.text(name),
      100,
      scrollable: find.byType(Scrollable).hitTestable().first,
    );
    await tester.ensureVisible(find.text(name));
    await tester.pumpAndSettle();
    await tap(tester, find.text(name));
    await tap(tester, find.text('Start'));
  }

  testWidgets('a workout sets the power and can be skipped through', (
    tester,
  ) async {
    final fake = FakeTrainer()..services = {fecService};
    await startWorkout(
      tester,
      app(fake, settings: MemorySettings(200)),
      'Easy spin',
    );

    // Half of 200 W to warm up, and no slope to set.
    expect(find.text('of 100 W'), findsOneWidget);
    expect(fake.written.last, targetPower(100));
    expect(find.text('Warm up'), findsOneWidget);
    expect(find.byTooltip('Steeper'), findsNothing);

    await tap(tester, find.byTooltip('Harder'));
    expect(fake.written.last, targetPower(105));
    await tap(tester, find.byTooltip('Skip step'));
    expect(find.text('Ride'), findsOneWidget);
    expect(fake.written.last, targetPower(126));

    await tap(tester, find.byTooltip('Skip step'));
    await tap(tester, find.byTooltip('Finish'));
    expect(find.textContaining('Workout complete'), findsOneWidget);
    expect(find.byTooltip('Steeper'), findsOneWidget);
    expect(fake.written.last, trackResistance(gradePercent: 0));

    await tap(tester, find.byTooltip('End ride'));
    await tap(tester, find.widgetWithText(FilledButton, 'End ride'));
    // The workout is over; the next connection rides freely.
    expect(find.textContaining('Next:'), findsNothing);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('a workout needs the FTP first', (tester) async {
    final settings = MemorySettings();
    await tester.pumpWidget(app(FakeTrainer(), settings: settings));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Workouts'));
    await tap(tester, find.text('Easy spin'));

    final start = find.widgetWithText(FilledButton, 'Start');
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    await tap(tester, find.text('Enter my FTP'));
    await tester.enterText(find.byType(TextField), '210');
    await tap(tester, find.text('Save'));

    expect(settings.ftp, 210);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
  });

  testWidgets('the fitness test offers to save the FTP it finds', (
    tester,
  ) async {
    final fake = FakeTrainer();
    final settings = MemorySettings();
    await startWorkout(
      tester,
      app(fake, settings: settings, now: tester.binding.clock.now),
      'Fitness test',
    );

    Future<void> pedalFor(int seconds, {int rpm = 90}) async {
      for (var i = 0; i < seconds; i++) {
        fake.ride(kmh: 30, rpm: rpm, watts: 200);
        await tester.pump(const Duration(seconds: 1));
      }
    }

    await pedalFor(375);
    await pedalFor(10, rpm: 20);
    await tester.pumpAndSettle();

    expect(find.textContaining('about 150 W'), findsOneWidget);
    await tap(tester, find.text('Save 150 W'));
    expect(settings.ftp, 150);
    await tester.pump(const Duration(seconds: 4));
  });

  for (final (name, size) in [
    ('a small upright phone', const Size(360, 640)),
    ('a phone on its side', const Size(915, 412)),
  ]) {
    testWidgets('a workout fits $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = FakeTrainer()..strapAround = true;
      // An overflow anywhere fails the test.
      await startWorkout(
        tester,
        app(
          fake,
          settings: MemorySettings(200)
            ..devices[DeviceRole.strap] = FakeTrainer.strap
            ..profile = const RiderProfile(age: 40),
        ),
        'Sweet spot',
      );
      fake.beat(150);
      await tester.pump();

      expect(find.byTooltip('Easier'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('a connected trainer is remembered', (tester) async {
    final settings = MemorySettings();
    await connect(tester, app(FakeTrainer(), settings: settings));

    expect(settings.devices[DeviceRole.trainer]?.id, 'neo');
  });

  testWidgets('the remembered strap is recorded with the ride', (tester) async {
    final fake = FakeTrainer()..strapAround = true;
    final store = MemoryRideStore();
    final settings = MemorySettings()
      ..devices[DeviceRole.strap] = FakeTrainer.strap;
    await connect(
      tester,
      app(
        fake,
        store: store,
        settings: settings,
        now: tester.binding.clock.now,
      ),
    );
    fake.beat(131);
    await pedal(tester, fake);

    expect(find.text('131'), findsOneWidget);
    expect(store.samples.values.single.last.heartRateBpm, 131);
    // Lets the last values go stale, which ends their timers.
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a strap can be added, read and forgotten', (tester) async {
    final fake = FakeTrainer()..strapAround = true;
    final settings = MemorySettings();
    await tester.pumpWidget(app(fake, settings: settings));
    await tester.pumpAndSettle();

    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('Add heart rate strap'));
    await tap(tester, find.text('HRM 123'));
    expect(settings.devices[DeviceRole.strap]?.id, 'strap');
    fake.beat(72);
    await tester.pump();
    expect(find.text('72 bpm'), findsOneWidget);

    await tap(tester, find.byTooltip('Forget strap'));
    expect(settings.devices[DeviceRole.strap], isNull);
    expect(fake.strapConnected, isFalse);
    expect(find.text('Add heart rate strap'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Connect stays in sight under an error', (tester) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // As on the phone: a long error, with a strap card and a last ride.
    final fake = FakeTrainer()
      ..strapAround = true
      ..connectError = StateError(
        'UniversalBleException: Code: UniversalBleErrorCode.unknownError, '
        'Message: Unknown Error 147, Details: Unknown Error 147',
      );
    final store = MemoryRideStore();
    await store.append('a', sample(0));
    await store.append('a', sample(1));
    await store.save('a');
    final settings = MemorySettings()
      ..devices[DeviceRole.strap] = FakeTrainer.strap;
    await connect(tester, app(fake, store: store, settings: settings));

    expect(find.textContaining('Could not connect'), findsOneWidget);
    expect(find.text('Connect').hitTestable(), findsOneWidget);
    // The technical side stays folded away until asked for.
    expect(find.textContaining('Unknown Error 147'), findsNothing);
    await tester.ensureVisible(find.text('Show details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unknown Error 147'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows why Bluetooth cannot be used', (tester) async {
    final fake = FakeTrainer()..prepareProblem = 'Turn Bluetooth on.';
    await tester.pumpWidget(app(fake));
    await tester.pumpAndSettle();

    expect(find.text('Turn Bluetooth on.'), findsOneWidget);
    expect(find.text('Search again'), findsOneWidget);
  });
}
