/// Everything on a route that is drawn once and then reused: the riders, the
/// trees and houses, the people cheering, and the words on signs.
library;

import 'dart:ui';

import 'package:flutter/painting.dart';

import 'rider_art.dart';

/// The things standing by the road, side by side in one picture.
const pineSprites = [
  Rect.fromLTWH(0, 0, 120, 200),
  Rect.fromLTWH(120, 0, 120, 200),
  Rect.fromLTWH(240, 0, 120, 200),
];
const rockSprite = Rect.fromLTWH(360, 80, 200, 120);
const houseSprite = Rect.fromLTWH(560, 60, 160, 140);

/// Six people cheering, each with arms low and arms high.
Rect fanSprite(int person, int pose) =>
    Rect.fromLTWH((person * 2 + pose) * 90.0, 200, 90, 150);

const fanColors = [
  Color(0xffe8453c),
  Color(0xff2f8fe0),
  Color(0xfff2c230),
  Color(0xffffffff),
  Color(0xff8b5fd6),
  Color(0xff21b47e),
];

class RideArt {
  final _riders = <(String, int, Pose, bool), RiderSprite>{};
  final _words = <(String, double, int), TextPainter>{};
  Image? _scenery;

  Image get scenery => _scenery ??= _drawScenery();

  /// The pedal turn of a rider, drawn the first time it is asked for. [own] is
  /// the big one followed; the others are seen from further off and need less.
  RiderSprite rider(
    String look,
    Color jersey, {
    Pose pose = Pose.rolling,
    bool own = false,
  }) => _riders.putIfAbsent(
    (look, jersey.toARGB32(), pose, own),
    () => RiderSprite(
      riderLook(look),
      jersey,
      pose: pose,
      // A tucked rider only has hair to move.
      // A rider waiting moves slowly, but still wants a smooth picture.
      frames: own
          ? pose.waits
                ? 36
                : pose == Pose.tucked
                ? 16
                : 32
          : 16,
      scale: own ? 1.5 : 1,
    ),
  );

  /// [text] laid out once, centered on where it is painted.
  void write(
    Canvas canvas,
    String text,
    Offset middle, {
    required double size,
    Color color = const Color(0xffffffff),
    double scale = 1,
    double squash = 1,
  }) {
    final painter = _laidOut(text, size, color);
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(scale, scale * squash);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
  }

  /// How wide [write] makes a text.
  double widthOf(String text, double size) =>
      _laidOut(text, size, const Color(0xffffffff)).width;

  TextPainter _laidOut(String text, double size, Color color) =>
      _words.putIfAbsent(
        (text, size, color.toARGB32()),
        () => TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: size,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
      );

  void dispose() {
    for (final sprite in _riders.values) {
      sprite.dispose();
    }
    _riders.clear();
    for (final painter in _words.values) {
      painter.dispose();
    }
    _words.clear();
    _scenery?.dispose();
    _scenery = null;
  }
}

Image _drawScenery() {
  final recorder = PictureRecorder();
  final c = Canvas(recorder);
  Paint fill(Color color) => Paint()..color = color;
  void shape(Color color, List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    c.drawPath(path..close(), fill(color));
  }

  void line(
    double x1,
    double y1,
    double x2,
    double y2,
    double w,
    Color color,
  ) => c.drawLine(
    Offset(x1, y1),
    Offset(x2, y2),
    Paint()
      ..color = color
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round,
  );

  // Three greens of pine.
  const greens = [Color(0xff1f4a2c), Color(0xff285a33), Color(0xff356b38)];
  for (var i = 0; i < 3; i++) {
    final x = i * 120.0 + 60;
    c.drawRect(
      Rect.fromLTWH(x - 6, 165, 12, 35),
      fill(const Color(0xff4a3526)),
    );
    for (final (y, w, h) in const [
      (175.0, 56.0, 62.0),
      (138.0, 47.0, 58.0),
      (102.0, 37.0, 54.0),
      (66.0, 26.0, 56.0),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(x - w, y)
          ..lineTo(x, y - h)
          ..lineTo(x + w, y)
          ..quadraticBezierTo(x, y - 13, x - w, y),
        fill(greens[i]),
      );
      shape(const Color(0x1affffff), [x - w, y, x, y - h, x - 2, y - 9]);
    }
  }

  shape(const Color(0xff8f8a80), [
    370, 200, 380, 142, 415, 102, 460, 100, 510, 112, 545, 152, 550, 200, //
  ]);
  shape(const Color(0xffbdb8ac), [
    415, 102, 460, 100, 450, 132, 430, 162, 390, 172, 395, 135, //
  ]);

  c.drawRect(
    const Rect.fromLTWH(580, 122, 120, 78),
    fill(const Color(0xffecdfcc)),
  );
  shape(const Color(0xff9b4433), [566, 126, 640, 68, 714, 126]);
  c.drawRect(
    const Rect.fromLTWH(628, 156, 24, 44),
    fill(const Color(0xff5b3a2a)),
  );
  for (final x in const [594.0, 664.0]) {
    c.drawRect(Rect.fromLTWH(x, 140, 22, 20), fill(const Color(0xfff6c65a)));
  }

  const skins = [Color(0xffd9a07a), Color(0xff7a4a30), Color(0xffe3b08c)];
  const hairs = [Color(0xff2a1a10), Color(0xff8c4a1d), Color(0xffd9b25c)];
  for (var v = 0; v < 6; v++) {
    for (var f = 0; f < 2; f++) {
      final at = fanSprite(v, f);
      final color = fanColors[v];
      final hop = f * 8.0;
      c
        ..save()
        ..translate(at.left, at.top);
      const trousers = Color(0xff22263c);
      line(38, 100 - hop, 34, 144 - hop, 11, trousers);
      line(52, 100 - hop, 56, 144 - hop, 11, trousers);
      line(45, 58 - hop, 45, 100 - hop, 30, color);
      // Some wear their hair long.
      if (v.isOdd) {
        line(36, 36 - hop, 32, 60 - hop, 9, hairs[v % 3]);
        line(54, 36 - hop, 58, 60 - hop, 9, hairs[v % 3]);
      }
      c
        ..drawOval(Rect.fromLTWH(32, 26 - hop, 26, 28), fill(skins[v % 3]))
        ..drawOval(Rect.fromLTWH(31, 23 - hop, 28, 18), fill(hairs[v % 3]));
      final left = f == 1 ? 30.0 : 48.0;
      final right = f == 1 ? 48.0 : 22.0;
      line(34, 62 - hop, 16, left, 8, color);
      line(56, 62 - hop, 74, right, 8, color);
      if (v.isEven) {
        line(74, right, 76, 3, 3, const Color(0xffdddddd));
        c.drawRect(
          f == 1
              ? const Rect.fromLTWH(42, 3, 34, 22)
              : const Rect.fromLTWH(76, 3, 13, 22),
          fill(fanColors[(v + 2) % 6]),
        );
      }
      c.restore();
    }
  }

  final picture = recorder.endRecording();
  final image = picture.toImageSync(1080, 350);
  picture.dispose();
  return image;
}
