/// Draws the icons that have to be pictures: for Android 7, for the web and the
/// banner for the TV. Newer phones draw theirs from
/// android/app/src/main/res/drawable, which holds the same shapes.
/// Run with: flutter test tool/make_icons.dart
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _ink = Color(0xFF241D3D);
const _sunset = [Color(0xFFF79A5E), Color(0xFFE8634F)];

/// The house goat around (0, 0): a path, what it is filled with, and how wide
/// its outline is.
const List<(String, int?, double)> _goat = [
  (
    'M-17 -32 C-24 -62 -48 -66 -58 -46 C-45 -50 -35 -43 -31 -22 Z',
    0xFFC99B62,
    2.8,
  ),
  ('M17 -32 C24 -62 48 -66 58 -46 C45 -50 35 -43 31 -22 Z', 0xFFC99B62, 2.8),
  ('M-29 -14 C-56 -24 -68 -6 -61 6 C-47 9 -35 3 -26 -2 Z', 0xFFF6ECD9, 2.8),
  ('M29 -14 C56 -24 68 -6 61 6 C47 9 35 3 26 -2 Z', 0xFFF6ECD9, 2.8),
  ('M-35 -8 C-49 -12 -54 -4 -52 1 C-44 2 -38 -1 -33 -3 Z', 0xFFE8A19A, 0.0),
  ('M35 -8 C49 -12 54 -4 52 1 C44 2 38 -1 33 -3 Z', 0xFFE8A19A, 0.0),
  ('M-10 50 C-12 66 -4 78 0 82 C4 78 12 66 10 50 Z', 0xFFDCCBAA, 2.8),
  (
    'M0 -38 C30 -38 36 -16 32 6 C29 26 25 40 20 50 C12 62 -12 62 -20 50 C-25 40 -29 26 -32 6 C-36 -16 -30 -38 0 -38 Z',
    0xFFF6ECD9,
    2.8,
  ),
  (
    'M-21 32 C-14 24 14 24 21 32 C22 52 12 58 0 58 C-12 58 -22 52 -21 32 Z',
    0xFFE9D5B7,
    0.0,
  ),
  (
    'M-26.0 -1 C-26.0 3.1420000000000003 -22.642 6.5 -18.5 6.5 C-14.358 6.5 -11.0 3.1420000000000003 -11.0 -1 Z',
    0xFF241D3D,
    0.0,
  ),
  (
    'M11.0 -1 C11.0 3.1420000000000003 14.358 6.5 18.5 6.5 C22.642 6.5 26.0 3.1420000000000003 26.0 -1 Z',
    0xFF241D3D,
    0.0,
  ),
  ('M-29 -2 L-8 -2 M8 -2 L29 -2', null, 3.4),
  ('M-9 36 Q-6 32 -4 37 M9 36 Q6 32 4 37', null, 2.4),
  ('M-11 48 Q0 50 11 48', null, 2.6),
  ('M-31 -27 C-30 -58 30 -58 31 -27 Z', 0xFF86E3CF, 2.6),
  ('M-33 -30 Q0 -40 33 -30 L33 -21 Q0 -31 -33 -21 Z', 0xFFFFFFFF, 2.6),
  ('M-4 -49 C-5 -42 -5 -38 -5 -34 M5 -49 C6 -42 6 -38 5 -34', null, 2.4),
];

/// Reads a path of absolute M, L, Q, C and Z steps, as in an SVG.
Path _path(String data) {
  final path = Path();
  for (final step in RegExp(r'([MLQCZ])([^MLQCZ]*)').allMatches(data)) {
    final n = [
      for (final number in RegExp(r'-?[0-9.]+').allMatches(step[2]!))
        double.parse(number[0]!),
    ];
    switch (step[1]) {
      case 'M':
        path.moveTo(n[0], n[1]);
      case 'L':
        path.lineTo(n[0], n[1]);
      case 'Q':
        path.quadraticBezierTo(n[0], n[1], n[2], n[3]);
      case 'C':
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      default:
        path.close();
    }
  }
  return path;
}

/// On Android's grid of 108, of which a phone shows the middle.
void _drawing(Canvas canvas) {
  canvas
    ..save()
    ..translate(54, 57)
    ..scale(.48);
  for (final (data, fill, width) in _goat) {
    final path = _path(data);
    if (fill != null) canvas.drawPath(path, Paint()..color = Color(fill));
    if (width > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = _ink,
      );
    }
  }
  canvas.restore();
}

Future<void> _save(
  ui.PictureRecorder recorder,
  String file,
  int width,
  int height,
) async {
  final image = await recorder.endRecording().toImage(width, height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(file)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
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
      _sunset,
    );
  final area = Rect.fromCircle(center: const Offset(54, 54), radius: shown / 2);
  if (round) {
    canvas.drawOval(area, back);
    canvas.clipPath(Path()..addOval(area));
  } else {
    canvas.drawRect(area, back);
  }
  _drawing(canvas);
  await _save(recorder, file, size, size);
}

/// The wide picture a TV shows in its row of apps.
Future<void> _banner(String file) async {
  final font = FontLoader('Outfit')
    ..addFont(
      File('assets/fonts/Outfit.ttf').readAsBytes().then(ByteData.sublistView),
    );
  await font.load();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const area = Rect.fromLTWH(0, 0, 320, 180);
  canvas
    ..clipRect(area)
    ..drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(320, 180),
          _sunset,
        ),
    )
    ..save()
    ..translate(-8, -6)
    ..scale(1.7);
  _drawing(canvas);
  canvas.restore();
  TextPainter(
      text: const TextSpan(
        text: 'Col du\nSofa',
        style: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 34,
          height: 1.12,
          fontWeight: FontWeight.w600,
          fontVariations: [FontVariation('wght', 600)],
          color: Color(0xFFFFFFFF),
        ),
      ),
      textDirection: TextDirection.ltr,
    )
    ..layout()
    ..paint(canvas, const Offset(172, 52));
  await _save(recorder, file, 320, 180);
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
      await _banner('android/app/src/main/res/drawable-xhdpi/banner.png');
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
