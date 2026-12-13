/// The weather where a route really is, and what it does to a ride.
library;

import 'dart:math';

/// What the sky is doing.
enum Sky {
  clear('sunny'),
  partly('some clouds'),
  cloudy('cloudy'),
  fog('fog'),
  drizzle('drizzle'),
  rain('rain'),
  freezingRain('freezing rain'),
  snow('snow'),
  thunder('thunderstorm'),
  hail('thunder and hail');

  const Sky(this.words);

  final String words;
}

/// Where the wind comes from, as seen by the rider.
enum WindSide {
  calm('Calm', ''),
  head('Headwind', 'harder'),
  tail('Tailwind', 'easier'),
  side('Side wind', 'little effect');

  const WindSide(this.words, this.effect);

  final String words;
  final String effect;
}

class Weather {
  const Weather({
    required this.temperature,
    required this.windKmh,
    required this.windFrom,
    required this.sky,
    this.strength = 1,
    this.night = false,
  });

  /// From the codes of the World Meteorological Organization, as weather
  /// services send them.
  factory Weather.coded(
    int code, {
    required double temperature,
    required double windKmh,
    required double windFrom,
    bool night = false,
  }) {
    final (sky, strength) = switch (code) {
      0 || 1 => (Sky.clear, 1),
      2 => (Sky.partly, 1),
      45 || 48 => (Sky.fog, 1),
      51 => (Sky.drizzle, 0),
      53 => (Sky.drizzle, 1),
      55 => (Sky.drizzle, 2),
      56 || 66 => (Sky.freezingRain, 0),
      57 || 67 => (Sky.freezingRain, 2),
      61 || 80 => (Sky.rain, 0),
      63 || 81 => (Sky.rain, 1),
      65 || 82 => (Sky.rain, 2),
      71 || 77 || 85 => (Sky.snow, 0),
      73 => (Sky.snow, 1),
      75 || 86 => (Sky.snow, 2),
      95 => (Sky.thunder, 2),
      96 => (Sky.hail, 1),
      99 => (Sky.hail, 2),
      _ => (Sky.cloudy, 1),
    };
    return Weather(
      temperature: temperature,
      windKmh: windKmh,
      windFrom: windFrom,
      sky: sky,
      strength: strength,
      night: night,
    );
  }

  /// In degrees Celsius.
  final double temperature;

  /// As forecasts give it, ten metres above the ground.
  final double windKmh;

  /// The direction the wind comes from, in degrees clockwise from north.
  final double windFrom;

  final Sky sky;

  /// How hard it comes down: 0 light, 1 steady, 2 heavy.
  final int strength;

  final bool night;

  /// Below this the air counts as still.
  static const _calm = 5.0;

  /// The share of the forecast wind left at the height of a rider.
  static const atRider = 0.6;

  String get words => sky == Sky.clear && night ? 'clear night' : sky.words;

  /// The part of the wind met head on, in km/h, riding towards [heading], in
  /// radians clockwise from north. Less than nothing pushes from behind.
  double against(double heading) => windKmh * cos(_from - heading);

  /// The part that blows across, in km/h; more than nothing comes from the
  /// right.
  double across(double heading) => windKmh * sin(_from - heading);

  WindSide side(double heading) {
    if (windKmh < _calm) return WindSide.calm;
    final part = against(heading) / windKmh;
    return part >= 0.5
        ? WindSide.head
        : part <= -0.5
        ? WindSide.tail
        : WindSide.side;
  }

  /// The way the wind blows as the rider sees it, in radians clockwise from
  /// straight ahead.
  double blows(double heading) => _from + pi - heading;

  double get _from => windFrom * pi / 180;
}

/// The weather at a place right now, or null when it cannot be had.
typedef WeatherSource = Future<Weather?> Function(double lat, double lon);
