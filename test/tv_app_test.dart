import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/routes/race.dart';
import 'package:mein_trainer/routes/race_face.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/ui/road_scene.dart';
import 'package:mein_trainer/ui/route_view.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/weather/weather.dart';
import 'package:mein_trainer/workouts/workout.dart';

void main() {
  late StreamController<TvMessage> phone;
  late ValueNotifier<bool> connected;

  final start = TvRideStart.of(
    'Test climb',
    RouteTrack.demoClimb(),
    rider: 'w-climber',
    jersey: 0xff27936d,
  );

  TvRideNow now({bool paused = false, double seconds = 754}) => TvRideNow(
    distance: 4000,
    seconds: seconds,
    speed: 17,
    paused: paused,
    watts: 263,
    heart: 158,
    cadence: 89,
    ftp: 250,
    maxHeartRate: 185,
    weather: const Weather(
      temperature: 9,
      windKmh: 18,
      windFrom: 0,
      sky: Sky.rain,
    ),
    news: 'You passed Tom!',
    chase: const ['Lea 25 m ahead'],
  );

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    phone = StreamController<TvMessage>(sync: true);
    connected = ValueNotifier(true);
    await tester.pumpWidget(
      TvApp(
        messages: phone.stream,
        connected: connected,
        keepAwake: (_) async {},
      ),
    );
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    unawaited(phone.close());
  }

  testWidgets('waits for a phone', (tester) async {
    await open(tester);
    connected.value = false;
    await tester.pump();
    expect(find.text('Up for a ride?'), findsOneWidget);
    await close(tester);
  });

  testWidgets('leads the rider on, step by step', (tester) async {
    await open(tester);
    phone.add(const TvHomeNow());
    await tester.pump();
    expect(find.text('Get on your bike.'), findsOneWidget);
    expect(find.text('Phone connected'), findsOneWidget);
    expect(find.text('Pedal a few turns to wake your trainer'), findsOneWidget);

    phone.add(const TvHomeNow(trainer: TvTrainer.found));
    await tester.pump();
    expect(find.text('There it is.'), findsOneWidget);
    expect(find.text('Trainer is awake'), findsOneWidget);
    expect(find.text('Tap Connect on your phone'), findsOneWidget);

    phone.add(const TvHomeNow(trainer: TvTrainer.connected));
    await tester.pump();
    expect(find.text('Where to today?'), findsOneWidget);
    for (final way in ['Free ride', 'Workout', 'Route']) {
      expect(find.text(way), findsOneWidget);
    }

    connected.value = false;
    await tester.pump();
    expect(find.text('Up for a ride?'), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows the ride it is told about', (tester) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now());
    await tester.pump();
    expect(find.text('263'), findsOneWidget);
    expect(find.text('watts  ·  hard'), findsOneWidget);
    expect(find.text('158'), findsOneWidget);
    expect(find.text('89'), findsOneWidget);
    expect(find.text('to the summit'), findsOneWidget);
    expect(find.textContaining('12:34 riding'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the goat comes up over the FTP, and not in a pause', (
    tester,
  ) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now());
    await tester.pump();
    final goat = find.text('Oh. We’re racing.');
    expect(goat, findsNothing);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(goat, findsOneWidget);
    phone.add(now(paused: true));
    await tester.pump();
    expect(goat, findsNothing);
    await close(tester);
  });

  testWidgets('says when the ride is paused, and when the phone is gone', (
    tester,
  ) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now())
      ..add(now(paused: true));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    connected.value = false;
    await tester.pump();
    expect(find.text('Waiting for your phone…'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the road of a free ride takes the slope and moves', (
    tester,
  ) async {
    await open(tester);
    TvRideNow free(double slope) => TvRideNow(
      distance: 120,
      seconds: 30,
      speed: 24,
      paused: false,
      slope: slope,
    );
    phone
      ..add(const TvRideStart(name: 'Free ride'))
      ..add(free(0));
    await tester.pump();

    // How the road is drawn right now.
    dynamic drawn() => tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(RoadScene),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((paint) => paint.painter)
        .firstWhere((painter) => '${painter.runtimeType}' == '_RoadPainter');

    final phases = <double>{};
    for (var i = 0; i < 240; i++) {
      if (i % 15 == 0) phone.add(free(12));
      await tester.pump(const Duration(milliseconds: 17));
      phases.add((drawn() as dynamic).motion.phase as double);
    }

    expect((drawn() as dynamic).motion.slope as double, greaterThan(10));
    expect(phases.length, greaterThan(30));
    await close(tester);
  });

  testWidgets('the clock changes when the second does, not before', (
    tester,
  ) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now(seconds: 100.3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.textContaining('01:40 riding'), findsOneWidget);

    // The phone says 101.1: a new second, shown once a moment has passed.
    phone.add(now(seconds: 101.1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('01:40 riding'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('01:41 riding'), findsOneWidget);

    // The same second said again changes nothing.
    phone.add(now(seconds: 101.6));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('01:41 riding'), findsOneWidget);
    await close(tester);
  });

  testWidgets('goes back to waiting when the ride ends', (tester) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now());
    await tester.pump();
    phone.add(const TvRideEnd());
    await tester.pump();
    expect(find.text('Get on your bike.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows the weather, the chase and the news of a route', (
    tester,
  ) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now());
    await tester.pump();
    expect(find.textContaining('18 km/h'), findsOneWidget);
    expect(find.textContaining('rain'), findsOneWidget);
    expect(find.text('Lea 25 m ahead'), findsOneWidget);
    expect(find.text('You passed Tom!'), findsOneWidget);
    await close(tester);
  });

  group('a race', () {
    Race race() => Race(
      RouteTrack.demoClimb(),
      RaceRules.sprint,
      rivals: [Rival('Lea', 'w-sprinter', 0, 200, 4008)],
      boxes: [6000],
    )..distance = 4000;

    /// The message as it arrives: through JSON and back.
    TvMessage told(RaceFace face, {TvZone? zone, double? box}) =>
        TvMessage.fromJson(
          jsonDecode(
            jsonEncode(
              TvRideNow(
                distance: 4000,
                seconds: 754,
                speed: 30,
                paused: false,
                race: face,
                zone: zone,
                box: box,
                others: const [
                  (
                    look: 'w-sprinter',
                    jersey: 1,
                    lane: 0.1,
                    tag: 'Lea',
                    faded: false,
                    distance: 4008,
                    speed: 30,
                  ),
                ],
              ).toJson(),
            ),
          ),
        )!;

    testWidgets('shows the drafting clock and what to do', (tester) async {
      await open(tester);
      final r = race()
        ..draft = Draft(
          Rival('Lea', 'w-sprinter', 0, 200, 4008),
          gap: 8,
          left: 16.4,
          passedYou: false,
          clockStopped: false,
        );
      phone
        ..add(start)
        ..add(told(RaceFace.of(r)));
      await tester.pump();
      expect(find.text('Drafting · pass Lea'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      await close(tester);
    });

    testWidgets('shows a card at once, and what is owed afterwards', (
      tester,
    ) async {
      await open(tester);
      final r = race();
      phone
        ..add(start)
        ..add(told(RaceFace.of(r)));
      await tester.pump();
      r.cards.add(RaceCard('Lea', 4000));
      phone.add(told(RaceFace.of(r, NoticeKind.card)));
      await tester.pump();
      expect(find.text('Blue card: drafting'), findsOneWidget);
      phone.add(told(RaceFace.of(r)));
      await tester.pump();
      expect(find.text('Blue card: drafting'), findsNothing);
      expect(find.text('00:30 at the box in 2.0 km'), findsOneWidget);
      await close(tester);
    });

    testWidgets('counts down in the penalty box', (tester) async {
      await open(tester);
      final r = race()..serving = 21.4;
      phone
        ..add(start)
        ..add(told(RaceFace.of(r)));
      await tester.pump();
      expect(find.text('Penalty box'), findsOneWidget);
      expect(find.text('00:22'), findsOneWidget);
      await close(tester);
    });

    testWidgets('lays the zone and the box on the road', (tester) async {
      await open(tester);
      phone
        ..add(start)
        ..add(
          told(
            RaceFace.of(race()),
            zone: (of: 0, color: 0xfff5b83d, strength: 0.5),
            box: 4100,
          ),
        );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      final motion = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => paint.painter)
          .whereType<RouteViewPainter>()
          .single
          .motion;
      expect(motion.zone?.of.tag, 'Lea');
      expect(motion.box, 4100);
      await close(tester);
    });

    testWidgets('shows how it went at the line', (tester) async {
      await open(tester);
      phone
        ..add(start)
        ..add(
          told(
            const RaceFace(
              place: '9th',
              riders: 24,
              toGo: '0.0 km to go',
              result: RaceResult(
                headline: 'Race finished',
                place: '9th',
                of: 'of 24 riders',
                rows: [
                  ('Riding time', '10:09'),
                  ('Drafting, km 2.4', '+ 02:00'),
                ],
                total: '12:09',
                remark: 'Without the card you would have been 1st.',
              ),
            ),
          ),
        );
      await tester.pump();
      expect(find.text('9th'), findsOneWidget);
      expect(find.text('12:09'), findsOneWidget);
      expect(
        find.text('Without the card you would have been 1st.'),
        findsOneWidget,
      );
      await close(tester);
    });
  });

  testWidgets('shows a free ride', (tester) async {
    await open(tester);
    phone
      ..add(const TvRideStart(name: 'Free ride'))
      ..add(
        const TvRideNow(
          distance: 12400,
          seconds: 61,
          speed: 28,
          paused: false,
          slope: 3.5,
          watts: 190,
        ),
      );
    await tester.pump();
    expect(find.text('12.40'), findsOneWidget);
    expect(find.text('3.5'), findsOneWidget);
    expect(find.text('190'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows a workout', (tester) async {
    await open(tester);
    phone
      ..add(
        const TvRideStart(
          name: 'Intervals',
          steps: [
            WorkoutStep('Work', Duration(minutes: 5), 1),
            WorkoutStep('Rest', Duration(minutes: 3), 0.5),
          ],
        ),
      )
      ..add(
        const TvRideNow(
          distance: 3000,
          seconds: 400,
          speed: 30,
          paused: false,
          watts: 248,
          workout: (
            title: 'Work',
            left: '04:32',
            below: 'Next: rest at 125 W · 8 min left',
            done: 0.1,
            target: 250,
            warning: 'Heart rate too high: the target is lowered.',
          ),
        ),
      );
    await tester.pump();
    expect(find.text('04:32'), findsOneWidget);
    expect(find.text('left in: Work'), findsOneWidget);
    expect(find.text('250'), findsOneWidget);
    expect(find.textContaining('Next: rest'), findsOneWidget);
    expect(find.textContaining('Heart rate too high'), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows what a saved ride came to', (tester) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now())
      ..add(const TvRideEnd([('Average power', '212 W')]));
    await tester.pump();
    expect(find.text('Well ridden'), findsOneWidget);
    expect(find.text('212 W'), findsOneWidget);
    await tester.pump(const Duration(seconds: 91));
    expect(find.text('Get on your bike.'), findsOneWidget);
    await close(tester);
  });
}
