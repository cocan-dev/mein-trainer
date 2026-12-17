/// An easter egg: ride over your FTP and the house goat leans into the picture
/// with race glasses on.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'average_power.dart';
import 'ride_hud.dart';

/// The goat, over the whole of a ride screen. Out of sight until the power has
/// gone over [ftp], and away again once the rider eases off.
class PeekingGoat extends StatefulWidget {
  const PeekingGoat({
    super.key,
    required this.power,
    required this.ftp,
    this.tv = false,
  });

  /// The watts as they come in.
  final ValueListenable<int?> power;

  /// On the TV he comes up from below, where no numbers are.
  final bool tv;

  /// Null without an FTP, and then there is nothing to go over.
  final int? ftp;

  /// The share of the FTP to drop under before he leaves, so that he does not
  /// bob in and out while the power hovers around it.
  static const leavesAt = 0.95;

  @override
  State<PeekingGoat> createState() => _PeekingGoatState();
}

class _PeekingGoatState extends State<PeekingGoat>
    with SingleTickerProviderStateMixin {
  late final AveragePower _power;
  late final _coming = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _here = false;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _power = AveragePower(widget.power)..addListener(_look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(PeekingGoat old) {
    super.didUpdateWidget(old);
    if (old.ftp != widget.ftp) _look();
  }

  @override
  void dispose() {
    _power.dispose();
    _coming.dispose();
    super.dispose();
  }

  void _look() {
    final watts = _power.value, ftp = widget.ftp;
    final here =
        watts != null &&
        ftp != null &&
        (_here ? watts >= ftp * PeekingGoat.leavesAt : watts > ftp);
    if (here == _here) return;
    _here = here;
    if (_still) {
      _coming.value = here ? 1 : 0;
    } else if (here) {
      _coming.forward();
    } else {
      _coming.reverse();
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _coming,
          builder: (context, _) => _coming.isDismissed
              ? const SizedBox.expand()
              : _scene(box.biggest, _coming.value),
        ),
      ),
    ),
  );

  Widget _scene(Size size, double t) {
    double part(double from, double to, Curve curve) =>
        curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));
    final tv = widget.tv;
    // The TV's ride is laid out for one size and scaled as a whole.
    final s = tv ? 1.7 : hudScale(size);
    final wide = size.width > size.height;
    final width = (tv
        ? 210.0
        : wide
        ? 128 * s
        : 172 * s);
    final height = width * _GoatPainter.box.height / _GoatPainter.box.width;
    final out = part(0, 0.6, Curves.easeOutBack);
    final goat = CustomPaint(
      size: Size(width, height),
      painter: _GoatPainter(glasses: part(0.2, 0.7, Curves.easeOutBack)),
    );
    final word = part(0.65, 0.9, Curves.easeOut);
    final bubble = Opacity(
      opacity: word,
      child: Transform.scale(
        scale: 0.7 + 0.3 * word,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 8 * s),
          decoration: BoxDecoration(
            color: const Color(0xfff6ecd9),
            borderRadius: BorderRadius.circular(17 * s),
          ),
          child: Text(
            'Oh. We’re racing.',
            style: TextStyle(
              fontSize: 15 * s,
              fontWeight: FontWeight.w600,
              color: const Color(0xff241d3d),
            ),
          ),
        ),
      ),
    );
    if (tv) {
      final top = size.height - height * (0.78 - 0.85 * (1 - out));
      return Stack(
        children: [
          Positioned(
            left: size.width * 0.35,
            top: top,
            child: Transform.rotate(angle: -12 * pi / 180, child: goat),
          ),
          Positioned(
            left: size.width * 0.37,
            top: size.height - height * 0.78 - 58,
            child: bubble,
          ),
        ],
      );
    }
    // Upright he leans in from the right, above the numbers. On a phone on its
    // side the numbers are there, so he hangs in from the top instead.
    if (wide) {
      return Stack(
        children: [
          Positioned(
            left: size.width * 0.54,
            top: -height * (0.3 + 0.8 * (1 - out)),
            child: Transform.rotate(angle: 162 * pi / 180, child: goat),
          ),
          Positioned(
            right: size.width * 0.46 + 6 * s,
            top: height * 0.36,
            child: bubble,
          ),
        ],
      );
    }
    return Stack(
      children: [
        Positioned(
          right: -width * (0.24 + 0.98 * (1 - out)),
          top: size.height * 0.61 - height,
          child: Transform.rotate(angle: -18 * pi / 180, child: goat),
        ),
        Positioned(
          right: 14 * s,
          top: size.height * 0.61 - height - 40 * s,
          child: bubble,
        ),
      ],
    );
  }
}

/// The house goat, for the places that want only his face. With [glasses] at 0
/// the race glasses sit up on his cap.
class GoatFace extends StatelessWidget {
  const GoatFace({super.key, required this.width, this.glasses = 0});

  final double width;
  final double glasses;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * _GoatPainter.box.height / _GoatPainter.box.width),
    painter: _GoatPainter(glasses: glasses),
  );
}

class _GoatPainter extends CustomPainter {
  const _GoatPainter({required this.glasses});

  /// 0 with the glasses still up over his cap, 1 with them on his nose.
  final double glasses;

  static const box = Rect.fromLTWH(-70, -68, 140, 156);

  static const _ink = Color(0xff241d3d);
  static const _horn = Color(0xffc99b62);
  static const _cream = Color(0xfff6ecd9);
  static const _pink = Color(0xffe8a19a);
  static const _mint = Color(0xff86e3cf);

  // A path, what it is filled with, and how wide its outline is. The same goat
  // as on the app icon, which tool/make_icons.dart draws.
  static final List<(Path, Color?, double)> _face = [
    for (final (data, fill, width) in const [
      (
        'M-17 -32 C-24 -62 -48 -66 -58 -46 C-45 -50 -35 -43 -31 -22 Z',
        _horn,
        2.8,
      ),
      ('M17 -32 C24 -62 48 -66 58 -46 C45 -50 35 -43 31 -22 Z', _horn, 2.8),
      ('M-29 -14 C-56 -24 -68 -6 -61 6 C-47 9 -35 3 -26 -2 Z', _cream, 2.8),
      ('M29 -14 C56 -24 68 -6 61 6 C47 9 35 3 26 -2 Z', _cream, 2.8),
      ('M-35 -8 C-49 -12 -54 -4 -52 1 C-44 2 -38 -1 -33 -3 Z', _pink, 0.0),
      ('M35 -8 C49 -12 54 -4 52 1 C44 2 38 -1 33 -3 Z', _pink, 0.0),
      (
        'M-10 50 C-12 66 -4 78 0 82 C4 78 12 66 10 50 Z',
        Color(0xffdccbaa),
        2.8,
      ),
      (
        'M0 -38 C30 -38 36 -16 32 6 C29 26 25 40 20 50 C12 62 -12 62 -20 50 '
            'C-25 40 -29 26 -32 6 C-36 -16 -30 -38 0 -38 Z',
        _cream,
        2.8,
      ),
      (
        'M-21 32 C-14 24 14 24 21 32 C22 52 12 58 0 58 C-12 58 -22 52 -21 32 Z',
        Color(0xffe9d5b7),
        0.0,
      ),
      (
        'M-26 -1 C-26 3.1 -22.6 6.5 -18.5 6.5 C-14.4 6.5 -11 3.1 -11 -1 Z '
            'M11 -1 C11 3.1 14.4 6.5 18.5 6.5 C22.6 6.5 26 3.1 26 -1 Z',
        _ink,
        0.0,
      ),
      ('M-29 -2 L-8 -2 M8 -2 L29 -2', null, 3.4),
      ('M-9 36 Q-6 32 -4 37 M9 36 Q6 32 4 37', null, 2.4),
      ('M-11 48 Q0 50 11 48', null, 2.6),
      ('M-31 -27 C-30 -58 30 -58 31 -27 Z', _mint, 2.6),
      (
        'M-33 -30 Q0 -40 33 -30 L33 -21 Q0 -31 -33 -21 Z',
        Color(0xffffffff),
        2.6,
      ),
      ('M-4 -49 C-5 -42 -5 -38 -5 -34 M5 -49 C6 -42 6 -38 5 -34', null, 2.4),
    ])
      (_path(data), fill, width),
  ];

  static final _lens = _path(
    'M-35 -13 Q0 -19 35 -13 C37 4 28 13 16 12 C9 11 5 3 0 3 '
    'C-5 3 -9 11 -16 12 C-28 13 -37 4 -35 -13 Z',
  );
  static final _shine = _path('M-27 -7 L-16 -9 M-27 0 L-10 -4');

  /// Reads a path of absolute M, L, Q, C and Z steps, as in an SVG.
  static Path _path(String data) {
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

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(Color color) => Paint()..color = color;
    Paint line(double width, [Color color = _ink]) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas
      ..scale(size.width / box.width)
      ..translate(-box.left, -box.top);
    for (final (path, color, width) in _face) {
      if (color != null) canvas.drawPath(path, fill(color));
      if (width > 0) canvas.drawPath(path, line(width));
    }
    canvas
      ..translate(0, -70 * (1 - glasses))
      ..drawPath(_lens, fill(const Color(0xff3a2f6b)))
      ..drawPath(_lens, line(2.8))
      ..drawPath(_shine, line(3, _mint));
  }

  @override
  bool shouldRepaint(_GoatPainter old) => old.glasses != glasses;
}
