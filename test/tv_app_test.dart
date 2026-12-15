import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_message.dart';

void main() {
  late StreamController<TvMessage> phone;
  late ValueNotifier<bool> connected;

  final start = TvRideStart.of(
    'Test climb',
    RouteTrack.demoClimb(),
    rider: 'w-climber',
    jersey: 0xff27936d,
    ftp: 250,
    maxHeartRate: 185,
  );

  TvRideNow now({bool paused = false}) => TvRideNow(
    distance: 4000,
    seconds: 754,
    speed: 17,
    paused: paused,
    watts: 263,
    heart: 158,
    cadence: 89,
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
    expect(find.text('Start a route on your phone'), findsOneWidget);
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

  testWidgets('goes back to waiting when the ride ends', (tester) async {
    await open(tester);
    phone
      ..add(start)
      ..add(now());
    await tester.pump();
    phone.add(const TvRideEnd());
    await tester.pump();
    expect(find.text('Start a route on your phone'), findsOneWidget);
    await close(tester);
  });
}
