import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mein_trainer/heart_rate/heart_rate_monitor.dart';
import 'package:mein_trainer/routes/route_ride.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/tv/tv_bar.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/ui/rider_art.dart';
import 'package:mein_trainer/ui/route_ride_screen.dart';

import 'fake_exporter.dart';
import 'fake_trainer.dart';
import 'memory_ride_store.dart';
import 'memory_settings.dart';

class _ListeningTv extends TvLink {
  _ListeningTv() : super.offline();

  final heard = <TvRideNow>[];

  @override
  void update(TvRideNow now) => heard.add(now);
}

void main() {
  testWidgets(
    'a rider who starts and does not pedal is nudged, on both screens',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var time = DateTime(2026, 12, 16, 10);
      final fake = FakeTrainer();
      final trainer = TrainerController(fake, now: () => time);
      await trainer.connect('trainer');
      final track = RouteTrack(
        spacing: 1000,
        elevations: [0, 0, 0, 0],
        headings: [0, 0, 0, 0],
      );
      final tv = _ListeningTv();
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => TvScope(link: tv, child: child!),
          home: RouteRideScreen(
            route: NamedRoute('flat', 'Flat', track),
            trainer: trainer,
            heartRate: HeartRateMonitor(fake),
            store: MemoryRideStore(),
            exporter: FakeExporter(),
            settings: MemorySettings(),
            keepAwake: (_) async {},
          ),
        ),
      );
      await tester.pump();

      Future<void> wait(double seconds) async {
        for (var i = 0; i < seconds * 10; i++) {
          time = time.add(const Duration(milliseconds: 100));
          fake.ride(kmh: 0, rpm: 0, watts: 0);
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await wait(3);
      expect(tv.heard.last.cheer, isNull, reason: 'too early');
      expect(tv.heard.last.pose, isNot('rolling'));
      await wait(4);
      final cheer = tv.heard.last.cheer;
      expect(cheer, isNotNull);
      expect(find.text(cheer!.text), findsOneWidget);
      expect(Pose.values.asNameMap()[tv.heard.last.pose]!.waits, isTrue);

      await wait(5);
      expect(
        tv.heard.last.cheer,
        isNull,
        reason: 'it goes after a few seconds',
      );

      await tester.pumpWidget(const SizedBox());
      await trainer.disconnect();
      await tester.pump(const Duration(seconds: 10));
    },
  );
}
