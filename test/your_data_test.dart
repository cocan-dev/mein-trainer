import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/backup/backup.dart';
import 'package:mein_trainer/backup/keeper.dart';
import 'package:mein_trainer/report/reporter.dart';
import 'package:mein_trainer/routes/pick_gpx.dart';
import 'package:mein_trainer/settings/rider_profile.dart';
import 'package:mein_trainer/settings/settings_store.dart';
import 'package:mein_trainer/settings/sharing.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/weather/weather.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_route_store.dart';
import 'memory_settings.dart';
import 'road.dart';

class _Tv extends TvLink {
  _Tv()
    : super(
        remembered: () async => null,
        remember: (_) async {},
        identity: () async => (key: '', name: ''),
        isPaired: (_) async => false,
        paired: (_) async {},
      );

  int stops = 0;

  @override
  Future<void> show({String? at}) async => status.value = TvStatus.connected;

  @override
  void stop() {
    stops++;
    status.value = TvStatus.off;
  }
}

/// Keeps what it is given in memory, and knows two kinds of file: `ok` and
/// `new`.
class _Keeper implements DataKeeper {
  bool erased = false;
  List<int>? restored;

  @override
  Future<List<int>> pack() async => utf8.encode('pack');

  @override
  Contents look(List<int> bytes) {
    final text = utf8.decode(bytes);
    if (text == 'new') throw const NewerBackup();
    if (text != 'ok') throw const NotABackup();
    return (rides: 12, routes: 1);
  }

  @override
  Future<void> restore(List<int> bytes) async => restored = bytes;

  @override
  Future<void> erase() async => erased = true;
}

class _Reporter implements Reporter {
  @override
  Future<AppInfo> about() async => (phone: 'Pixel', version: '1');

  @override
  Future<bool> email({
    required String to,
    required String subject,
    required String body,
  }) async => true;
}

void main() {
  setUp(() {
    final device =
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    device.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(device.clearAccessibilityFeaturesTestValue);
    // Tall enough for the whole page.
  });

  TrainerApp app({
    MemorySettings? settings,
    _Keeper? keeper,
    _Tv? tv,
    FakeExporter? exporter,
    PickRoute? pick,
    WeatherSource? weather,
    MemoryRouteStore? routes,
    FakeTrainer? trainer,
    bool withKeeper = true,
  }) => TrainerApp(
    ble: trainer ?? FakeTrainer(),
    store: MemoryRideStore(),
    exporter: exporter ?? FakeExporter(),
    keepAwake: (_) async {},
    settings: settings ?? MemorySettings(),
    routes: routes ?? MemoryRouteStore(),
    pickRoute: pick ?? () async => null,
    weather: weather,
    tv: tv,
    reporter: _Reporter(),
    keeper: withKeeper ? (keeper ?? _Keeper()) : null,
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openYourData(WidgetTester tester, Widget app) async {
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('Your data'));
  }

  group('what may leave the phone', () {
    test('is all on until the rider says otherwise', () {
      expect(Sharing.fromText(''), const Sharing());
      expect(
        Sharing.fromText('weather=off\ntv=on'),
        const Sharing(weather: false),
      );
      expect(
        Sharing.fromText(const Sharing(tv: false).toText()),
        const Sharing(tv: false),
      );
    });

    test('is kept in a file', () async {
      final directory = await Directory.systemTemp.createTemp('sharing');
      addTearDown(() => directory.delete(recursive: true));
      final store = FileSettingsStore(() async => directory);

      expect(await store.readSharing(), const Sharing());
      await store.writeSharing(const Sharing(weather: false, tv: false));
      expect(
        await FileSettingsStore(() async => directory).readSharing(),
        const Sharing(weather: false, tv: false),
      );
    });
  });

  group('the folder keeper', () {
    test('saves, wipes and brings back', () async {
      final directory = await Directory.systemTemp.createTemp('keeper');
      addTearDown(() => directory.delete(recursive: true));
      await File('${directory.path}/ftp').writeAsString('250');
      await File('${directory.path}/sharing').writeAsString('tv=off');
      await Directory('${directory.path}/rides').create();
      await File('${directory.path}/rides/a.ride').writeAsString('{}');
      final keeper = FolderKeeper(() async => directory);

      final bytes = await keeper.pack();
      expect(keeper.look(bytes), (rides: 1, routes: 0));
      expect(() => keeper.look([1, 2, 3]), throwsA(isA<NotABackup>()));

      await keeper.erase();
      expect(await File('${directory.path}/ftp').exists(), isFalse);
      expect(await File('${directory.path}/sharing').exists(), isFalse);
      expect(await File('${directory.path}/rides/a.ride').exists(), isFalse);

      await keeper.restore(bytes);
      expect(await File('${directory.path}/ftp').readAsString(), '250');
      expect(await File('${directory.path}/rides/a.ride').exists(), isTrue);
      // Not in a backup: the switches belong to the phone.
      expect(await File('${directory.path}/sharing').exists(), isFalse);
    });
  });

  testWidgets('nothing about it is offered without a keeper', (tester) async {
    await tester.pumpWidget(app(withKeeper: false));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Profile'));
    expect(find.text('Your data'), findsNothing);
  });

  testWidgets('the page says what stays and what leaves', (tester) async {
    await openYourData(tester, app());
    expect(find.text('Stays on this phone'), findsOneWidget);
    expect(find.text('Leaves this phone'), findsOneWidget);
    expect(find.text('Save a backup'), findsOneWidget);
    expect(find.text('Delete all my data'), findsOneWidget);
    // Reporting is a card of its own, not one of the things that leave.
    final leaves = tester.getTopLeft(find.text('Leaves this phone')).dy;
    final report = tester.getTopLeft(find.text('Report a problem')).dy;
    final tv = tester.getTopLeft(find.text('Your TV')).dy;
    expect(report, greaterThan(tv));
    expect(leaves, lessThan(tv));
    expect(
      find.ancestor(
        of: find.text('Report a problem'),
        matching: find.byType(Card),
      ),
      isNot(
        equals(
          find.ancestor(of: find.text('Your TV'), matching: find.byType(Card)),
        ),
      ),
    );
  });

  testWidgets('the TV is switched off here, and the button goes', (
    tester,
  ) async {
    final settings = MemorySettings();
    final tv = _Tv();
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(settings: settings, tv: tv));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show on TV'), findsOneWidget);

    await tap(tester, find.byTooltip('Show on TV'));
    expect(find.text('Showing on your TV'), findsOneWidget);

    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('Your data'));
    await tap(tester, find.widgetWithText(SwitchListTile, 'Your TV'));

    expect(tv.stops, 1);
    expect(settings.sharing.tv, isFalse);
    expect(settings.sharing.weather, isTrue);
    expect(find.text('Showing on your TV'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show on TV'), findsNothing);

    // And it comes back when switched on again.
    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('Your data'));
    await tap(tester, find.widgetWithText(SwitchListTile, 'Your TV'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show on TV'), findsOneWidget);
  });

  testWidgets('with the weather switched off, no weather is asked for', (
    tester,
  ) async {
    final asked = <(double, double)>[];
    final routes = MemoryRouteStore();
    await routes.add((id: 'own-1', name: 'North', gpx: road([(3000, 2)])));
    final settings = MemorySettings()..sharing = const Sharing(weather: false);
    tester.view
      ..physicalSize = const Size(412, 915)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        settings: settings,
        routes: routes,
        weather: (lat, lon) async {
          asked.add((lat, lon));
          return null;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tap(tester, find.text('Connect'));
    await tap(tester, find.text('Routes'));
    await tap(tester, find.text('North'));
    await tap(tester, find.text('Start ride'));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('a backup is saved under the day it was made', (tester) async {
    final exporter = FakeExporter();
    await openYourData(tester, app(exporter: exporter));
    await tap(tester, find.text('Save a backup'));
    expect(
      exporter.saved.single,
      matches(r'^col-du-sofa-\d{4}-\d\d-\d\d\.backup$'),
    );
    expect(find.text('Backup saved.'), findsOneWidget);
  });

  group('restoring', () {
    PickRoute picking(String text) =>
        () async => (name: 'x.backup', bytes: utf8.encode(text));

    testWidgets('asks first, then brings it back and starts over', (
      tester,
    ) async {
      final keeper = _Keeper();
      await openYourData(tester, app(keeper: keeper, pick: picking('ok')));
      await tap(tester, find.text('Restore'));
      expect(find.text('Bring this back?'), findsOneWidget);
      expect(find.textContaining('12 rides and 1 route'), findsOneWidget);
      expect(keeper.restored, isNull);

      await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
      expect(keeper.restored, utf8.encode('ok'));
      // Back on the Ride tab.
      expect(find.text('Your data'), findsNothing);
      expect(find.text('Back: 12 rides and 1 route.'), findsOneWidget);
    });

    testWidgets('leaves everything alone when the rider says no', (
      tester,
    ) async {
      final keeper = _Keeper();
      await openYourData(tester, app(keeper: keeper, pick: picking('ok')));
      await tap(tester, find.text('Restore'));
      await tap(tester, find.text('Cancel'));
      expect(keeper.restored, isNull);
    });

    testWidgets('says so for a file that is not a backup', (tester) async {
      final keeper = _Keeper();
      await openYourData(tester, app(keeper: keeper, pick: picking('no')));
      await tap(tester, find.text('Restore'));
      expect(
        find.text('That file is not a Col du Sofa backup.'),
        findsOneWidget,
      );
      expect(keeper.restored, isNull);
    });

    testWidgets('says to update for a backup from a newer app', (tester) async {
      await openYourData(tester, app(pick: picking('new')));
      await tap(tester, find.text('Restore'));
      expect(
        find.text('That backup comes from a newer app. Update this app first.'),
        findsOneWidget,
      );
    });

    testWidgets('does nothing when the rider backs out of picking', (
      tester,
    ) async {
      final keeper = _Keeper();
      await openYourData(tester, app(keeper: keeper));
      await tap(tester, find.text('Restore'));
      expect(find.text('Bring this back?'), findsNothing);
      expect(keeper.restored, isNull);
    });
  });

  group('deleting', () {
    testWidgets('asks once, then wipes it and lets go of the TV', (
      tester,
    ) async {
      final keeper = _Keeper();
      final tv = _Tv();
      final settings = MemorySettings(250)
        ..profile = const RiderProfile(weightKg: 80)
        ..sharing = const Sharing(weather: false);
      await openYourData(
        tester,
        app(keeper: keeper, tv: tv, settings: settings),
      );
      await tap(tester, find.text('Delete all my data'));
      expect(find.text('Delete all my data?'), findsOneWidget);
      expect(keeper.erased, isFalse);

      await tap(
        tester,
        find.widgetWithText(FilledButton, 'Delete all my data'),
      );
      expect(keeper.erased, isTrue);
      expect(tv.stops, 1);
    });

    testWidgets('keeps everything when the rider says no', (tester) async {
      final keeper = _Keeper();
      await openYourData(tester, app(keeper: keeper));
      await tap(tester, find.text('Delete all my data'));
      await tap(tester, find.text('Cancel'));
      expect(keeper.erased, isFalse);
    });
  });
}
