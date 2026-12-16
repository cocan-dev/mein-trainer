import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A weight set by sliding a ruler under a needle: it follows the thumb, keeps
/// going after a flick and settles on a whole kilo.
class WeightRuler extends StatefulWidget {
  const WeightRuler({super.key, required this.kilos, required this.onChanged});

  static const lightest = 30;
  static const heaviest = 200;

  /// Where the ruler starts.
  final int kilos;
  final void Function(int) onChanged;

  @override
  State<WeightRuler> createState() => _WeightRulerState();
}

/// How far apart two kilos are on the ruler.
const _gap = 12.0;

class _WeightRulerState extends State<WeightRuler>
    with SingleTickerProviderStateMixin {
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.kilos.toDouble(),
  )..addListener(_moved);
  late int _kilos = widget.kilos;

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  void _moved() {
    final kilos = _at.value.round();
    if (kilos == _kilos) return;
    setState(() => _kilos = kilos);
    HapticFeedback.selectionClick();
    widget.onChanged(kilos);
  }

  double _within(double kilos) => kilos.clamp(
    WeightRuler.lightest.toDouble(),
    WeightRuler.heaviest.toDouble(),
  );

  void _letGo(double kilosPerSecond) {
    final free = FrictionSimulation(0.05, _at.value, kilosPerSecond);
    final goal = _within(free.finalX.roundToDouble());
    final way = (goal - _at.value).abs();
    _at.animateTo(
      goal,
      duration: Duration(milliseconds: 220 + min(580, way * 14).round()),
      curve: Curves.easeOutCubic,
    );
  }

  void _step(int by) {
    _at.stop();
    _at.value = _within((_kilos + by).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    const quiet = Color(0xffc3bfd8);
    return Semantics(
      slider: true,
      label: 'Weight',
      value: '$_kilos kg',
      increasedValue: '${min(_kilos + 1, WeightRuler.heaviest)} kg',
      decreasedValue: '${max(_kilos - 1, WeightRuler.lightest)} kg',
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragDown: (_) => _at.stop(),
        onHorizontalDragUpdate: (drag) =>
            _at.value = _within(_at.value - drag.delta.dx / _gap),
        onHorizontalDragEnd: (drag) =>
            _letGo(-(drag.primaryVelocity ?? 0) / _gap),
        onHorizontalDragCancel: () => _letGo(0),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: '$_kilos',
                  children: const [
                    TextSpan(
                      text: ' kg',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w500,
                        color: quiet,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 96,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 92,
              width: double.infinity,
              child: CustomPaint(
                painter: _Ruler(
                  _at,
                  Theme.of(context).colorScheme.primary,
                  DefaultTextStyle.of(context).style.fontFamily,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Slide to set',
              style: TextStyle(fontSize: 13, color: quiet),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ruler extends CustomPainter {
  _Ruler(this.at, this.needle, this.font) : super(repaint: at);

  final Animation<double> at;
  final Color needle;
  final String? font;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final reach = (middle / _gap).ceil() + 2;
    final first = max(WeightRuler.lightest, at.value.floor() - reach);
    final last = min(WeightRuler.heaviest, at.value.ceil() + reach);
    for (var kilos = first; kilos <= last; kilos++) {
      final x = middle + (kilos - at.value) * _gap;
      // Fades out towards both ends.
      final out = ((x - middle).abs() / middle - 0.5) / 0.5;
      final seen = 1 - out.clamp(0.0, 1.0);
      if (seen == 0) continue;
      final (height, strength) = kilos % 10 == 0
          ? (46.0, 0.65)
          : kilos % 5 == 0
          ? (34.0, 0.4)
          : (22.0, 0.25);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 1, 8, 2, height),
          const Radius.circular(1),
        ),
        Paint()..color = Colors.white.withValues(alpha: strength * seen),
      );
      if (kilos % 10 != 0) continue;
      final number = TextPainter(
        text: TextSpan(
          text: '$kilos',
          style: TextStyle(
            fontFamily: font,
            fontSize: 14,
            color: const Color(0xffaaa5c4).withValues(alpha: seen),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      number
        ..paint(canvas, Offset(x - number.width / 2, 66))
        ..dispose();
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(middle - 2, 0, 4, 62),
        const Radius.circular(2),
      ),
      Paint()..color = needle,
    );
  }

  @override
  bool shouldRepaint(_Ruler old) => old.needle != needle || old.font != font;
}
