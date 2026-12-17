import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/heart_rate/heart_rate_monitor.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/sound/sound_out.dart';
import 'package:mein_trainer/sound/sound_scope.dart';
import 'package:mein_trainer/sound/sound_settings.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_settings.dart';

class _Speaker implements SoundOut {
  final loops = <Sound, double>{};
  var silenced = 0;

  @override
  void loop(Sound sound, double volume) => loops[sound] = volume;

  @override
  void play(Sound sound, double volume) {}

  @override
  void say(String id, double volume) {}

  @override
  void silence() {
    silenced++;
    loops.clear();
  }

  bool get windy => (loops[Sound.wind] ?? 0) > 0.05;
}

class _Tv extends TvLink {
  _Tv() : super.offline();

  final started = <TvRideStart>[];

  @override
  void startRide(TvRideStart ride) => started.add(ride);

  @override
  void update(TvRideNow now) {}
}

void main() {
  group('on the phone', () {
    late _Speaker speaker;
    late _Tv tv;
    late MemorySettings settings;
    late FakeTrainer fake;
    late TrainerController trainer;
    late DateTime time;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      time = DateTime(2026, 12, 17, 10);
      fake = FakeTrainer();
      trainer = TrainerController(fake, now: () => time);
      await trainer.connect('trainer');
      speaker = _Speaker();
      tv = _Tv();
      settings = MemorySettings();
      final center = SoundCenter(out: speaker, store: settings);
      final track = RouteTrack(
        spacing: 1000,
        elevations: [0, 0, 0, 0],
        headings: [0, 0, 0, 0],
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => SoundScope(
            center: center,
            child: TvScope(link: tv, child: child!),
          ),
          home: RouteRideScreen(
            route: NamedRoute('flat', 'Flat', track),
            trainer: trainer,
            heartRate: HeartRateMonitor(fake),
            store: MemoryRideStore(),
            exporter: FakeExporter(),
            settings: settings,
            keepAwake: (_) async {},
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> ride(WidgetTester tester, double seconds) async {
      for (var i = 0; i < seconds * 10; i++) {
        time = time.add(const Duration(milliseconds: 100));
        fake.ride(kmh: 40, rpm: 90, watts: 260);
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await trainer.disconnect();
      await tester.pump(const Duration(seconds: 10));
    }

    testWidgets('the wind blows while the rider rides', (tester) async {
      await open(tester);
      await ride(tester, 10);
      expect(speaker.windy, isTrue);
      await leave(tester);
      expect(speaker.loops, isEmpty, reason: 'leaving the ride is silent');
    });

    testWidgets('a TV that is connected plays instead', (tester) async {
      await open(tester);
      await ride(tester, 10);
      expect(speaker.windy, isTrue);
      tv.status.value = TvStatus.connected;
      await ride(tester, 1);
      expect(speaker.loops, isEmpty);
      await ride(tester, 5);
      expect(speaker.loops, isEmpty);
      await leave(tester);
    });

    testWidgets('and the phone takes over when the TV drops', (tester) async {
      await open(tester);
      tv.status.value = TvStatus.connected;
      await ride(tester, 10);
      expect(speaker.loops, isEmpty);
      tv.status.value = TvStatus.reconnecting;
      await ride(tester, 10);
      expect(speaker.windy, isTrue);
      await leave(tester);
    });

    testWidgets('unless the rider wants it on the phone', (tester) async {
      await open(tester);
      await settings.writeSound(const SoundSettings(playOn: PlayOn.phone));
      await ride(tester, 0.5);
      // The screen reads what the rider wants as it goes; give it the change.
      final center = SoundScope.of(tester.element(find.byType(Scaffold).first));
      await center!.reload();
      tv.status.value = TvStatus.connected;
      await ride(tester, 10);
      expect(speaker.windy, isTrue);
      await leave(tester);
    });

    testWidgets('and not at all when it is switched off', (tester) async {
      await open(tester);
      final center = SoundScope.of(tester.element(find.byType(Scaffold).first));
      await center!.change(const SoundSettings(on: false));
      await ride(tester, 10);
      expect(speaker.loops, isEmpty);
      await leave(tester);
    });

    testWidgets('the TV is told what the rider wants to hear', (tester) async {
      await open(tester);
      expect(tv.started, hasLength(1));
      expect(tv.started.single.sound, const SoundSettings().toText());
      await leave(tester);
    });
  });

  group('on the TV', () {
    late StreamController<TvMessage> phone;
    late ValueNotifier<bool> connected;
    late _Speaker speaker;

    final start = TvRideStart.of(
      'Flat',
      RouteTrack(
        spacing: 1000,
        elevations: [0, 0, 0, 0],
        headings: [0, 0, 0, 0],
      ),
      rider: 'w-climber',
      jersey: 0xff27936d,
    );

    TvRideStart startWith(String? sound) => TvRideStart(
      name: start.name,
      spacing: start.spacing,
      elevations: start.elevations,
      headings: start.headings,
      rider: start.rider,
      jersey: start.jersey,
      sound: sound,
    );

    TvRideNow now({double speed = 40, bool paused = false}) =>
        TvRideNow(distance: 500, seconds: 60, speed: speed, paused: paused);

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      phone = StreamController<TvMessage>(sync: true);
      connected = ValueNotifier(true);
      speaker = _Speaker();
      await tester.pumpWidget(
        TvApp(
          messages: phone.stream,
          connected: connected,
          keepAwake: (_) async {},
          sound: speaker,
        ),
      );
    }

    Future<void> hear(WidgetTester tester, TvRideNow message) async {
      for (var i = 0; i < 60; i++) {
        phone.add(message);
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      unawaited(phone.close());
    }

    testWidgets('plays the wind of the ride it is shown', (tester) async {
      await open(tester);
      phone.add(startWith(null));
      await hear(tester, now());
      expect(speaker.windy, isTrue);
      await close(tester);
    });

    testWidgets('stops while the ride is paused', (tester) async {
      await open(tester);
      phone.add(startWith(null));
      await hear(tester, now());
      await hear(tester, now(paused: true));
      expect(speaker.loops, isEmpty);
      await close(tester);
    });

    testWidgets('is quiet when the rider wants the sound on the phone', (
      tester,
    ) async {
      await open(tester);
      phone.add(startWith(const SoundSettings(playOn: PlayOn.phone).toText()));
      await hear(tester, now());
      expect(speaker.loops, isEmpty);
      await close(tester);
    });

    testWidgets('is quiet when the rider switched the sound off', (
      tester,
    ) async {
      await open(tester);
      phone.add(startWith(const SoundSettings(on: false).toText()));
      await hear(tester, now());
      expect(speaker.loops, isEmpty);
      await close(tester);
    });

    testWidgets('keeps to the volume the rider chose', (tester) async {
      await open(tester);
      phone.add(startWith(null));
      await hear(tester, now());
      final loud = speaker.loops[Sound.wind]!;
      phone.add(startWith(const SoundSettings(volume: 0.2).toText()));
      await hear(tester, now());
      expect(speaker.loops[Sound.wind]!, lessThan(loud / 2));
      await close(tester);
    });

    testWidgets('goes quiet when the phone is gone', (tester) async {
      await open(tester);
      phone.add(startWith(null));
      await hear(tester, now());
      expect(speaker.windy, isTrue);
      connected.value = false;
      await tester.pump();
      expect(speaker.loops, isEmpty);
      await close(tester);
    });

    testWidgets('the rider\'s wishes travel with the start of a ride', (
      tester,
    ) async {
      const wishes = SoundSettings(volume: 0.4, playOn: PlayOn.tv);
      final sent = startWith(wishes.toText());
      final read = TvMessage.fromJson(sent.toJson());
      expect(read, isA<TvRideStart>());
      expect((read as TvRideStart).sound, wishes.toText());
      final old = TvMessage.fromJson(startWith(null).toJson());
      expect((old as TvRideStart).sound, isNull);
    });

    testWidgets('and from a phone that says nothing, plays everything', (
      tester,
    ) async {
      await open(tester);
      phone.add(startWith(null));
      await hear(tester, now());
      expect(speaker.windy, isTrue);
      await close(tester);
    });
  });
}
