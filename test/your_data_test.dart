import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/app.dart';
import 'package:mein_trainer/backup/backup.dart';
import 'package:mein_trainer/backup/keeper.dart';
import 'package:mein_trainer/backup/sealed.dart';
import 'package:mein_trainer/backup/secure_screen.dart';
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

/// Remembers what it was asked to hide and to copy.
class _Secure implements SecureScreen {
  final hidden = <bool>[];
  String? copied;

  @override
  Future<void> hide(bool on) async => hidden.add(on);

  @override
  Future<void> copySecret(String text) async => copied = text;
}

class _Tv extends TvLink {
  _Tv() : super.offline();

  int stops = 0;
  final paired = <String>['a1b2c3d4e5f60718'];

  @override
  Future<List<String>> pairedTvs() async => [...paired];

  @override
  Future<void> forget(String tv) async => paired.remove(tv);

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
  Future<List<int>> pack() async => utf8.encode('ok');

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
    _Secure? secure,
    PickRoute? pick,
    WeatherSource? weather,
    MemoryRouteStore? routes,
    FakeTrainer? trainer,
    bool withKeeper = true,
    bool offerSetup = false,
  }) => TrainerApp(
    ble: trainer ?? FakeTrainer(),
    store: MemoryRideStore(),
    exporter: exporter ?? FakeExporter(),
    secureScreen: secure ?? const PlainScreen(),
    keepAwake: (_) async {},
    settings: settings ?? MemorySettings(),
    routes: routes ?? MemoryRouteStore(),
    pickRoute: pick ?? () async => null,
    weather: weather,
    tv: tv,
    reporter: _Reporter(),
    keeper: withKeeper ? (keeper ?? _Keeper()) : null,
    offerSetup: offerSetup,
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
    await tap(tester, find.text('Backup and privacy'));
  }

  group('what may leave the phone', () {
    test('is all off until the rider says otherwise', () {
      expect(const Sharing(), const Sharing(weather: false, tv: false));
      expect(Sharing.fromText(''), const Sharing());
      expect(
        Sharing.fromText('weather=on\ntv=off'),
        const Sharing(weather: true),
      );
      expect(
        Sharing.fromText(const Sharing(tv: true).toText()),
        const Sharing(tv: true),
      );
    });

    test('is kept in a file', () async {
      final directory = await Directory.systemTemp.createTemp('sharing');
      addTearDown(() => directory.delete(recursive: true));
      final store = FileSettingsStore(() async => directory);

      // Never asked is not the same as asked and said no.
      expect(await store.readSharing(), isNull);
      await store.writeSharing(const Sharing());
      expect(
        await FileSettingsStore(() async => directory).readSharing(),
        const Sharing(),
      );
      await store.writeSharing(const Sharing(weather: true, tv: true));
      expect(
        await FileSettingsStore(() async => directory).readSharing(),
        const Sharing(weather: true, tv: true),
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
    expect(find.text('Backup and privacy'), findsNothing);
  });

  testWidgets('the page says what stays, what leaves, and starts off', (
    tester,
  ) async {
    await openYourData(tester, app());
    expect(find.text('Stays on this phone'), findsOneWidget);
    expect(find.text('Leaves this phone'), findsOneWidget);
    expect(find.text('Save a backup'), findsOneWidget);
    expect(find.text('Delete all my data'), findsOneWidget);
    // Reporting has its place in the profile, not here.
    expect(find.text('Report a problem'), findsNothing);
    // Both start off, and the weather says what it does for the ride.
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'The weather'),
          )
          .value,
      isFalse,
    );
    expect(find.textContaining('feel the wind'), findsOneWidget);
    final leaves = tester.getTopLeft(find.text('Leaves this phone')).dy;
    final tv = tester.getTopLeft(find.text('Your TV')).dy;
    expect(leaves, lessThan(tv));
  });

  testWidgets('the TV is off until it is switched on, and off again here', (
    tester,
  ) async {
    final settings = MemorySettings()..sharing = const Sharing(tv: true);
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
    await tap(tester, find.text('Backup and privacy'));
    await tap(tester, find.widgetWithText(SwitchListTile, 'Your TV'));

    expect(tv.stops, 1);
    expect(settings.sharing!.tv, isFalse);
    expect(settings.sharing!.weather, isFalse);
    expect(find.text('Showing on your TV'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show on TV'), findsNothing);

    // And it comes back when switched on again.
    await tap(tester, find.byTooltip('Profile'));
    await tap(tester, find.text('Backup and privacy'));
    await tap(tester, find.widgetWithText(SwitchListTile, 'Your TV'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show on TV'), findsOneWidget);
  });

  group('paired TVs', () {
    testWidgets('are listed with the TV on, and one can be forgotten', (
      tester,
    ) async {
      final settings = MemorySettings()..sharing = const Sharing(tv: true);
      final tv = _Tv();
      await openYourData(tester, app(settings: settings, tv: tv));
      expect(find.text('Your TV'), findsNWidgets(2));
      expect(find.text('Locked. ID A1B2'), findsOneWidget);

      await tap(tester, find.text('Forget'));
      expect(find.text('Forget this TV?'), findsOneWidget);
      expect(tv.paired, isNotEmpty);
      await tap(tester, find.widgetWithText(FilledButton, 'Forget this TV'));
      expect(tv.paired, isEmpty);
      expect(find.text('Locked. ID A1B2'), findsNothing);
    });

    testWidgets('are not forgotten when the rider says no', (tester) async {
      final settings = MemorySettings()..sharing = const Sharing(tv: true);
      final tv = _Tv();
      await openYourData(tester, app(settings: settings, tv: tv));
      await tap(tester, find.text('Forget'));
      await tap(tester, find.text('Cancel'));
      expect(tv.paired, isNotEmpty);
    });

    testWidgets('are not listed with the TV off', (tester) async {
      await openYourData(tester, app(tv: _Tv()));
      expect(find.text('Forget'), findsNothing);
    });
  });

  for (final (on, name) in [(false, 'switched off'), (true, 'switched on')]) {
    testWidgets('with the weather $name, it is asked for only when on', (
      tester,
    ) async {
      final asked = <(double, double)>[];
      final routes = MemoryRouteStore();
      await routes.add((id: 'own-1', name: 'North', gpx: road([(3000, 2)])));
      final settings = MemorySettings()..sharing = Sharing(weather: on);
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
      expect(asked.isNotEmpty, on);
    });
  }

  group('a rider who set the app up before', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    testWidgets('is asked once what may leave the phone', (tester) async {
      tester.view
        ..physicalSize = const Size(412, 915)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = MemorySettings(250);
      await tester.pumpWidget(app(settings: settings, offerSetup: true));
      await settle(tester);

      expect(find.text('Show the weather on your routes?'), findsOneWidget);
      expect(find.text('1 OF 2'), findsOneWidget);
      await tester.tap(find.text('No, thanks'));
      await settle(tester);
      expect(find.text('Show your rides on your TV?'), findsOneWidget);
      await tester.tap(find.text('Yes, use my TV'));
      await settle(tester);

      expect(find.text('Workouts'), findsOneWidget);
      expect(settings.sharing, const Sharing(tv: true));

      // Not again.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(settings: settings, offerSetup: true));
      await settle(tester);
      expect(find.text('Show the weather on your routes?'), findsNothing);
      expect(find.text('Workouts'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('is not asked when it has said no already', (tester) async {
      final settings = MemorySettings(250)..sharing = const Sharing();
      await tester.pumpWidget(app(settings: settings, offerSetup: true));
      await settle(tester);
      expect(find.text('Show the weather on your routes?'), findsNothing);
      expect(find.text('Workouts'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  });

  group('saving a backup', () {
    final keyText = RegExp(r'^([0-9A-Z]{4}-){12}[0-9A-Z]{4}$');
    Finder theKey() => find.byWidgetPredicate(
      (w) => w is Text && keyText.hasMatch(w.data ?? ''),
    );

    testWidgets('makes a key, hides it and asks for the tick first', (
      tester,
    ) async {
      final secure = _Secure();
      final exporter = FakeExporter();
      await openYourData(tester, app(exporter: exporter, secure: secure));
      await tap(tester, find.text('Save a backup'));

      expect(find.text('Your key for this backup'), findsOneWidget);
      expect(secure.hidden, [true]);
      // The key is dots until the rider asks.
      expect(theKey(), findsNothing);
      expect(find.textContaining('Key ID: '), findsOneWidget);
      await tap(tester, find.text('Show'));
      expect(theKey(), findsOneWidget);

      await tap(tester, find.text('Copy the key'));
      expect(secure.copied, matches(keyText));
      expect((tester.widget(theKey()) as Text).data, secure.copied);
      // The note about the copy goes away on its own.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // Nothing is saved until the rider says the key is safe.
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save the backup'),
            )
            .onPressed,
        isNull,
      );
      expect(exporter.saved, isEmpty);
      await tap(tester, find.byType(CheckboxListTile));
      await tap(tester, find.text('Save the backup'));

      final id = RegExp(r'-([0-9A-Z]{4})\.backup$')
          .firstMatch(exporter.saved.single)!
          .group(1)!;
      expect(
        exporter.saved.single,
        matches(r'^col-du-sofa-\d{4}-\d\d-\d\d-[0-9A-Z]{4}\.backup$'),
      );
      expect(find.text('Backup saved'), findsOneWidget);
      expect(find.textContaining('Locked with key $id'), findsOneWidget);
      // The key is no longer on screen.
      expect(theKey(), findsNothing);
      // The file opens with the key that was shown, and with no other.
      final file = exporter.files.values.single;
      expect(isSealed(file), isTrue);
      expect(sealedId(file), id);
      expect(
        utf8.decode(await unseal(file, BackupKey.parse(secure.copied!)!)),
        'ok',
      );
      await expectLater(
        unseal(file, BackupKey.generate()),
        throwsA(isA<WrongKey>()),
      );

      await tap(tester, find.text('Done'));
      expect(secure.hidden, [true, false]);
      expect(find.text('Backup and privacy'), findsOneWidget);
    });

    testWidgets('makes a new key for the next backup', (tester) async {
      final secure = _Secure();
      final exporter = FakeExporter();
      await openYourData(tester, app(exporter: exporter, secure: secure));
      final keys = <String>[];
      for (var i = 0; i < 2; i++) {
        await tap(tester, find.text('Save a backup'));
        await tap(tester, find.text('Show'));
        keys.add((tester.widget(theKey()) as Text).data!);
        await tap(tester, find.byType(CheckboxListTile));
        await tap(tester, find.text('Save the backup'));
        await tap(tester, find.text('Done'));
      }
      expect(keys.first, isNot(keys.last));
      expect(exporter.saved, hasLength(2));
    });

    testWidgets('saves nothing when the rider leaves', (tester) async {
      final exporter = FakeExporter();
      await openYourData(tester, app(exporter: exporter));
      await tap(tester, find.text('Save a backup'));
      await tap(tester, find.byType(CheckboxListTile));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(exporter.saved, isEmpty);
      expect(find.text('Backup and privacy'), findsOneWidget);
    });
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
      expect(find.text('Backup and privacy'), findsNothing);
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

    group('a locked backup', () {
      final key = BackupKey.parse(
        'K7QM-2XD4-PW9R-T6HB-VN3C-8JFA-Y5ZE-GV2M-A1B2-C3D4-E5F6-G7H8-J9K0',
      )!;
      late List<int> file;

      setUp(() async {
        file = await seal(utf8.encode('ok'), key);
      });

      PickRoute locked() =>
          () async => (
            name: 'col-du-sofa-2026-12-17-${key.id}.backup',
            bytes: Uint8List.fromList(file),
          );

      Future<void> typeKey(WidgetTester tester, String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tap(tester, find.widgetWithText(FilledButton, 'Open'));
      }

      testWidgets('asks for the key by its name, then brings it back', (
        tester,
      ) async {
        final keeper = _Keeper();
        final secure = _Secure();
        await openYourData(
          tester,
          app(keeper: keeper, pick: locked(), secure: secure),
        );
        await tap(tester, find.text('Restore'));
        expect(find.text('Open this backup'), findsOneWidget);
        expect(find.text('Locked with key ${key.id}'), findsOneWidget);
        expect(find.textContaining('Paste key ${key.id}'), findsOneWidget);
        expect(secure.hidden, [true]);
        expect(keeper.restored, isNull);

        await typeKey(tester, key.text.toLowerCase());
        expect(find.text('Bring this back?'), findsOneWidget);
        expect(find.textContaining('The key fits. 12 rides'), findsOneWidget);
        expect(keeper.restored, isNull);
        await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
        expect(keeper.restored, utf8.encode('ok'));
        expect(find.text('Back: 12 rides and 1 route.'), findsOneWidget);
      });

      testWidgets('says which key it got and which it needs', (tester) async {
        final keeper = _Keeper();
        await openYourData(tester, app(keeper: keeper, pick: locked()));
        await tap(tester, find.text('Restore'));
        final other = BackupKey.generate();
        await typeKey(tester, other.text);
        expect(
          find.text(
            'That is key ${other.id}. This backup needs key ${key.id}.',
          ),
          findsOneWidget,
        );
        expect(keeper.restored, isNull);

        // And the right one still works afterwards.
        await tester.enterText(find.byType(TextField), key.text);
        await tap(tester, find.widgetWithText(FilledButton, 'Open'));
        expect(find.text('Bring this back?'), findsOneWidget);
      });

      testWidgets('says so when what was typed cannot be a key', (
        tester,
      ) async {
        await openYourData(tester, app(pick: locked()));
        await tap(tester, find.text('Restore'));
        await typeKey(tester, 'hello');
        expect(find.textContaining('doesn’t look like a key'), findsOneWidget);
      });

      testWidgets('says so when the file is damaged', (tester) async {
        file = [...file]..[file.length - 3] ^= 1;
        final keeper = _Keeper();
        await openYourData(tester, app(keeper: keeper, pick: locked()));
        await tap(tester, find.text('Restore'));
        await typeKey(tester, key.text);
        expect(find.textContaining('file is damaged'), findsOneWidget);
        expect(keeper.restored, isNull);
      });

      testWidgets('leaves everything alone on cancel', (tester) async {
        final keeper = _Keeper();
        final secure = _Secure();
        await openYourData(
          tester,
          app(keeper: keeper, pick: locked(), secure: secure),
        );
        await tap(tester, find.text('Restore'));
        await tap(tester, find.text('Cancel'));
        expect(find.text('Backup and privacy'), findsOneWidget);
        expect(secure.hidden, [true, false]);
        expect(keeper.restored, isNull);
      });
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
