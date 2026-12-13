import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/ftms/ftms.dart';
import 'package:mein_trainer/trainer/trainer_controller.dart';
import 'package:mein_trainer/weather/open_meteo.dart';
import 'package:mein_trainer/weather/weather.dart';

import 'fake_trainer.dart';

/// Wind of 20 km/h coming from the east.
const _east = Weather(
  temperature: 12,
  windKmh: 20,
  windFrom: 90,
  sky: Sky.clear,
);

void main() {
  group('wind', () {
    test('is met head on when riding into it', () {
      expect(_east.side(pi / 2), WindSide.head);
      expect(_east.against(pi / 2), closeTo(20, 0.001));
      // Arrow pointing back at the rider.
      expect(cos(_east.blows(pi / 2)), closeTo(-1, 0.001));
    });

    test('pushes when riding away from it', () {
      expect(_east.side(-pi / 2), WindSide.tail);
      expect(_east.against(-pi / 2), closeTo(-20, 0.001));
    });

    test('crosses from the right when heading north', () {
      expect(_east.side(0), WindSide.side);
      expect(_east.against(0), closeTo(0, 0.001));
      expect(_east.across(0), closeTo(20, 0.001));
    });

    test('counts as calm when weak', () {
      const still = Weather(
        temperature: 12,
        windKmh: 3,
        windFrom: 0,
        sky: Sky.clear,
      );

      expect(still.side(0), WindSide.calm);
    });
  });

  group('Open-Meteo', () {
    test('is told the place only roughly', () {
      final uri = openMeteoUri(48.21234, 16.37891);

      expect(uri.host, 'api.open-meteo.com');
      expect(uri.queryParameters['latitude'], '48.2');
      expect(uri.queryParameters['longitude'], '16.4');
    });

    test('is understood', () {
      final weather = parseOpenMeteo(
        '{"current":{"temperature_2m":8.4,"weather_code":65,'
        '"wind_speed_10m":14.2,"wind_direction_10m":250,"is_day":0}}',
      )!;

      expect(weather.temperature, 8.4);
      expect(weather.sky, Sky.rain);
      expect(weather.strength, 2);
      expect(weather.windKmh, 14.2);
      expect(weather.windFrom, 250);
      expect(weather.night, isTrue);
    });

    test('gives nothing when something is missing', () {
      expect(parseOpenMeteo('{"current":{"temperature_2m":8}}'), isNull);
      expect(parseOpenMeteo('no weather today'), isNull);
    });
  });

  group('the trainer', () {
    test(
      'is told the wind on a page of its own, only when it changes',
      () async {
        final fake = FakeTrainer()..services = {fecService};
        final trainer = TrainerController(fake);
        await trainer.connect('neo');
        fake.written.clear();

        trainer.setHeadwind(12.6);
        await Future<void>.delayed(Duration.zero);
        trainer.setSlope(2);
        await Future<void>.delayed(Duration.zero);
        await trainer.disconnect();

        expect(fake.written, [
          windResistance(headwindKmh: 12),
          trackResistance(gradePercent: 0),
          trackResistance(gradePercent: 2),
          // Letting go, the air is still again.
          windResistance(headwindKmh: 0),
          trackResistance(gradePercent: 0),
        ]);
      },
    );

    test('gets a tailwind as less than nothing', () {
      // Data byte 6, counted from -127.
      expect(windResistance(headwindKmh: -20)[10], 107);
    });

    test('of the standard kind gets the wind with the slope', () async {
      final fake = FakeTrainer();
      final trainer = TrainerController(fake);
      await trainer.connect('neo');
      fake.written.clear();

      trainer.setHeadwind(18);
      await Future<void>.delayed(Duration.zero);

      expect(
        fake.written.single,
        Command.simulation(gradePercent: 0, windSpeedMs: 5),
      );
      await trainer.disconnect();
    });
  });
}
