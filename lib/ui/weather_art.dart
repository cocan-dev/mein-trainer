/// The sky as the weather has it, and what falls out of it, painted into the
/// road view. Without weather the view keeps its own fair sky.
library;

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';
import 'dart:ui' as ui show Gradient;

import '../weather/weather.dart';

/// A number from 0 to 1 that is the same every time for the same [n].
double _random(int n) {
  final v = sin(n * 311.7) * 43758.5453;
  return v - v.floorToDouble();
}

const _nightTop = Color(0xff0b0e28);
const _nightBottom = Color(0xff2a2f57);

/// The colors of the sky at the top and at the horizon, [fair] being those of
/// a fine day.
(Color, Color) skyColors(Weather? weather, (Color, Color) fair) {
  if (weather == null) return fair;
  final (share, top, bottom) = switch (weather.sky) {
    Sky.clear => (0.0, 0xff000000, 0xff000000),
    Sky.partly => (0.15, 0xff8b96a8, 0xffc5ccd6),
    Sky.cloudy => (0.85, 0xff8b96a8, 0xffc5ccd6),
    Sky.fog => (0.95, 0xffb6bdc8, 0xffdadde3),
    Sky.drizzle => (0.85, 0xff6f7a8c, 0xffaab2bf),
    Sky.rain || Sky.freezingRain => (0.92, 0xff535d70, 0xff8f98a8),
    Sky.snow => (0.9, 0xffa3adc0, 0xffe6e9f1),
    Sky.thunder || Sky.hail => (0.95, 0xff2c3147, 0xff666b82),
  };
  final day = (
    Color.lerp(fair.$1, Color(top), share)!,
    Color.lerp(fair.$2, Color(bottom), share)!,
  );
  if (!weather.night) return day;
  return (
    Color.lerp(day.$1, _nightTop, 0.9)!,
    Color.lerp(day.$2, _nightBottom, 0.85)!,
  );
}

/// Hills far off take some of the color of a dull or dark sky.
Color farColor(Weather? weather, Color hill, Color horizonSky) {
  if (weather == null) return hill;
  final dull = switch (weather.sky) {
    Sky.clear || Sky.partly => 0.0,
    Sky.fog => 0.7,
    Sky.snow => 0.45,
    _ => 0.25,
  };
  final seen = Color.lerp(hill, horizonSky, dull)!;
  return weather.night ? Color.lerp(seen, _nightTop, 0.55)! : seen;
}

final _cloud = Path()
  ..addOval(const Rect.fromLTWH(-46, -8, 40, 22))
  ..addOval(const Rect.fromLTWH(-24, -22, 42, 36))
  ..addOval(const Rect.fromLTWH(4, -14, 36, 28))
  ..addOval(const Rect.fromLTWH(-32, -2, 66, 18));

/// Sun or moon, stars and clouds. [sun] is where the sun or moon stands, [turn]
/// how far the view has swung round, and [across] the wind that moves the
/// clouds.
void paintHeavens(
  Canvas canvas,
  Weather weather, {
  required double width,
  required double horizon,
  required double topInset,
  required Offset sun,
  required Color sunColor,
  required double turn,
  required double across,
  required double clock,
}) {
  final open = weather.sky == Sky.clear || weather.sky == Sky.partly;
  if (open && weather.night) {
    final star = Paint()..color = const Color(0xccffffff);
    for (var i = 0; i < 45; i++) {
      final x = (_random(i) * width * 1.5 - turn) % (width * 1.5);
      canvas.drawCircle(
        Offset(x, topInset + _random(i + 90) * horizon * 0.8),
        0.6 + _random(i + 45),
        star,
      );
    }
    canvas
      ..drawCircle(sun, 26, Paint()..color = const Color(0x22e8ecff))
      ..drawCircle(sun, 14, Paint()..color = const Color(0xffeef0fa))
      ..drawCircle(
        sun + const Offset(-4, -3),
        3,
        Paint()..color = const Color(0xffcdd2e6),
      )
      ..drawCircle(
        sun + const Offset(5, 4),
        2,
        Paint()..color = const Color(0xffcdd2e6),
      );
  } else if (open) {
    canvas
      ..drawCircle(sun, 38, Paint()..color = sunColor.withValues(alpha: 0.18))
      ..drawCircle(sun, 26, Paint()..color = sunColor.withValues(alpha: 0.3))
      ..drawCircle(sun, 17, Paint()..color = sunColor);
  }

  final (count, color) = switch (weather.sky) {
    Sky.clear || Sky.fog => (0, 0xffffffff),
    Sky.partly => (5, 0xfff6f8fd),
    Sky.cloudy => (12, 0xffdde1ea),
    Sky.drizzle => (12, 0xffaab1c0),
    Sky.rain || Sky.freezingRain => (13, 0xff767f92),
    Sky.snow => (11, 0xffcdd3e0),
    Sky.thunder || Sky.hail => (14, 0xff454b63),
  };
  final paint = Paint()
    ..color = weather.night
        ? Color.lerp(Color(color), _nightTop, 0.7)!
        : Color(color);
  final round = width * 1.4;
  for (var i = 0; i < count; i++) {
    // Clouds drift even on a still day, and with the wind that crosses.
    final drift = clock * (2 + across * 0.4);
    final x = (_random(i + 200) * round - turn - drift) % round - width * 0.2;
    final y = topInset + horizon * (0.05 + _random(i + 230) * 0.5);
    final size = 0.7 + _random(i + 260) * 1.1;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(size)
      ..drawPath(_cloud, paint)
      ..restore();
  }
}

/// What the air does to the land: fog hides the distance, rain and night
/// darken it, snow pales it. [top] is how high the land reaches.
void paintHaze(
  Canvas canvas,
  Weather? weather,
  Size size,
  double top,
  double horizon,
) {
  if (weather == null) return;
  final land = Rect.fromLTRB(0, top, size.width, size.height);
  final tint = switch (weather.sky) {
    Sky.drizzle => 0x1f1b2340,
    Sky.rain || Sky.freezingRain => 0x331b2340,
    Sky.thunder || Sky.hail => 0x4d121630,
    Sky.snow => 0x42ffffff,
    Sky.cloudy => 0x141b2340,
    Sky.fog => 0x40dadde3,
    Sky.clear || Sky.partly => 0,
  };
  if (tint != 0) canvas.drawRect(land, Paint()..color = Color(tint));
  if (weather.night) {
    canvas.drawRect(land, Paint()..color = const Color(0x70070a20));
  }
  if (weather.sky == Sky.fog) {
    final bank = weather.night ? 0xff4a5070 : 0xffdadde3;
    canvas.drawRect(
      Rect.fromLTRB(0, horizon - 90, size.width, horizon + 150),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, horizon - 90),
          Offset(0, horizon + 150),
          [
            Color(bank).withValues(alpha: 0),
            Color(bank).withValues(alpha: 0.95),
            Color(bank).withValues(alpha: 0),
          ],
          [0, 0.4, 1],
        ),
    );
  }
}

/// Rain, snow and hail in front of everything, leaning with the wind that
/// crosses, and now and then a flash of lightning.
void paintFalling(
  Canvas canvas,
  Weather? weather,
  Size size, {
  required double across,
  required double horizon,
  required double clock,
}) {
  if (weather == null) return;
  final lean = (-across / 60).clamp(-0.6, 0.6);
  final strength = weather.strength;
  final w = size.width, h = size.height;

  Offset at(int i, double speed) {
    final y =
        (_random(i + 1) * h + clock * speed * (0.8 + _random(i + 2) * 0.4)) % h;
    return Offset((_random(i) * w + lean * y) % w, y);
  }

  void streaks(int count, double speed, double long, double thick, int color) {
    final points = Float32List(count * 4);
    for (var i = 0; i < count; i++) {
      final from = at(i * 3, speed);
      points
        ..[i * 4] = from.dx
        ..[i * 4 + 1] = from.dy
        ..[i * 4 + 2] = from.dx + lean * long
        ..[i * 4 + 3] = from.dy + long;
    }
    canvas.drawRawPoints(
      PointMode.lines,
      points,
      Paint()
        ..color = Color(color)
        ..strokeWidth = thick,
    );
  }

  void pellets(int count, double speed, double wide, double sway, int color) {
    final points = Float32List(count * 2);
    for (var i = 0; i < count; i++) {
      final p = at(i * 5 + 1000, speed);
      points
        ..[i * 2] = p.dx + sin(clock * 1.6 + i) * sway
        ..[i * 2 + 1] = p.dy;
    }
    canvas.drawRawPoints(
      PointMode.points,
      points,
      Paint()
        ..color = Color(color)
        ..strokeWidth = wide
        ..strokeCap = StrokeCap.round,
    );
  }

  switch (weather.sky) {
    case Sky.drizzle:
      streaks(70 + strength * 50, 330, 9, 1.2, 0x99cfe6ff);
    case Sky.rain:
      streaks(80 + strength * 70, 820, 22, 1.8, 0xb3cfe6ff);
    case Sky.freezingRain:
      streaks(70 + strength * 50, 700, 16, 1.8, 0xb3cfe6ff);
      pellets(30 + strength * 20, 500, 3.5, 0, 0xddffffff);
    case Sky.snow:
      pellets(60 + strength * 60, 55, 4, 14, 0xf2ffffff);
      pellets(25 + strength * 25, 85, 7, 20, 0xccffffff);
    case Sky.thunder:
      streaks(220, 900, 26, 2, 0xb3cfe6ff);
    case Sky.hail:
      streaks(90, 850, 20, 1.6, 0x99cfe6ff);
      pellets(40 + strength * 30, 720, 6, 0, 0xfff4f7ff);
    case Sky.clear || Sky.partly || Sky.cloudy || Sky.fog:
      return;
  }

  // One soft flash every seven seconds, never a flicker.
  final stormy = weather.sky == Sky.thunder || weather.sky == Sky.hail;
  if (!stormy || clock < 1 || clock % 7 > 0.25) return;
  final x = w * (0.2 + _random((clock / 7).floor()) * 0.6);
  canvas
    ..drawRect(Offset.zero & size, Paint()..color = const Color(0x1fffffff))
    ..drawPath(
      Path()..addPolygon([
        Offset(x, horizon * 0.15),
        Offset(x - 14, horizon * 0.45),
        Offset(x + 2, horizon * 0.45),
        Offset(x - 16, horizon * 0.85),
      ], false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xfffff6c8),
    );
}
