/// Draws the icons that have to be pictures: for Android 7 and for the web.
/// Newer phones draw theirs from android/app/src/main/res/drawable, which holds
/// the same shapes. Run with: flutter test tool/make_icons.dart
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _rider = Color(0xFF1D2149);

/// On Android's grid of 108, of which a phone shows the middle.
void _drawing(Canvas canvas) {
  canvas
    ..translate(54, 56)
    ..rotate(-12 * pi / 180)
    ..translate(-54, -56);
  Paint line(double width, [Color color = _rider]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;
  Path path(List<(double, double)> points) =>
      Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], false);

  canvas
    ..drawCircle(const Offset(39, 62), 10, line(3.6))
    ..drawCircle(const Offset(69, 62), 10, line(3.6))
    ..drawPath(
      path([(39, 62), (49, 49), (63, 49), (54, 62), (39, 62)]),
      line(3.6),
    )
    ..drawPath(path([(49, 49), (47, 45)]), line(3.6))
    ..drawPath(path([(63, 49), (69, 62)]), line(3.6))
    ..drawPath(path([(48, 43), (60, 35), (66, 43), (72, 44)]), line(4.6))
    ..drawPath(path([(49, 44), (57, 52), (53, 62)]), line(4.6))
    ..drawCircle(const Offset(66, 30), 5.5, Paint()..color = _rider)
    ..drawPath(path([(26, 74), (82, 74)]), line(4, const Color(0xFFFFFFFF)));
}

/// An icon of [size] pixels showing [shown] units of the grid around its
/// middle: round, or filling the square for the web to cut.
Future<void> _write(
  String file,
  int size, {
  double shown = 72,
  bool round = true,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(size / shown)
    ..translate(shown / 2 - 54, shown / 2 - 54);
  final back = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(18, 18),
      const Offset(90, 90),
      const [Color(0xFFFFB257), Color(0xFFEE5F6B)],
    );
  final area = Rect.fromCircle(center: const Offset(54, 54), radius: shown / 2);
  if (round) {
    canvas.drawOval(area, back);
    canvas.clipPath(Path()..addOval(area));
  } else {
    canvas.drawRect(area, back);
  }
  _drawing(canvas);
  final image = await recorder.endRecording().toImage(size, size);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(file).writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('draws the icons', (tester) async {
    await tester.runAsync(() async {
      for (final (density, size) in const [
        ('mdpi', 48),
        ('hdpi', 72),
        ('xhdpi', 96),
        ('xxhdpi', 144),
        ('xxxhdpi', 192),
      ]) {
        await _write(
          'android/app/src/main/res/mipmap-$density/ic_launcher.png',
          size,
        );
      }
      await _write('web/favicon.png', 32);
      for (final size in const [192, 512]) {
        await _write('web/icons/Icon-$size.png', size);
        await _write(
          'web/icons/Icon-maskable-$size.png',
          size,
          shown: 90,
          round: false,
        );
      }
    });
  });
}
