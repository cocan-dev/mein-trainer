import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'effort.dart';

/// The heart rate, with a heart that beats in time with it.
class HeartBadge extends StatefulWidget {
  const HeartBadge({super.key, required this.bpm, this.maxHeartRate});

  /// Null while the strap has no reading.
  final ValueListenable<int?> bpm;

  /// Colors the badge by heart rate zone, when known.
  final int? maxHeartRate;

  @override
  State<HeartBadge> createState() => _HeartBadgeState();
}

class _HeartBadgeState extends State<HeartBadge>
    with SingleTickerProviderStateMixin {
  static const _red = Color(0xffff5a5f);

  /// One heartbeat from start to end.
  late final _beat = AnimationController(vsync: this);

  /// Two thumps close together, then rest, the way a heart does it.
  late final _size = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.05), weight: 12),
    TweenSequenceItem(tween: Tween(begin: 1.05, end: 1.22), weight: 12),
    TweenSequenceItem(tween: Tween(begin: 1.22, end: 1.0), weight: 21),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 45),
  ]).animate(_beat);

  @override
  void initState() {
    super.initState();
    widget.bpm.addListener(_keepTime);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keepTime();
  }

  @override
  void didUpdateWidget(HeartBadge old) {
    super.didUpdateWidget(old);
    old.bpm.removeListener(_keepTime);
    widget.bpm.addListener(_keepTime);
    _keepTime();
  }

  @override
  void dispose() {
    widget.bpm.removeListener(_keepTime);
    _beat.dispose();
    super.dispose();
  }

  void _keepTime() {
    final bpm = widget.bpm.value;
    if (bpm == null || MediaQuery.disableAnimationsOf(context)) {
      _beat.reset();
      return;
    }
    final period = Duration(milliseconds: 60000 ~/ bpm.clamp(30, 220));
    if (_beat.isAnimating && _beat.duration == period) return;
    _beat
      ..duration = period
      ..repeat(); // carries on from where the beat is
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.bpm,
      builder: (context, bpm, _) {
        final max = widget.maxHeartRate;
        final zone = bpm == null || max == null
            ? null
            : heartZone(bpm, max).color;
        final color = zone ?? _red;
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            // Only this corner is redrawn while the heart beats.
            RepaintBoundary(
              child: CustomPaint(
                painter: _Ripple(_beat, color),
                child: SizedBox.square(
                  dimension: 40,
                  child: ScaleTransition(
                    scale: _size,
                    child: Icon(
                      bpm == null ? Icons.favorite_border : Icons.favorite,
                      size: 28,
                      color: bpm == null ? Colors.white60 : color,
                      semanticLabel: 'Heart rate',
                    ),
                  ),
                ),
              ),
            ),
            Text(
              bpm?.toString() ?? '–',
              style: TextStyle(
                color: zone ?? Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A ring that spreads from the heart with every beat.
class _Ripple extends CustomPainter {
  _Ripple(this.beat, this.color) : super(repaint: beat);

  final AnimationController beat;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = beat.value / 0.8;
    if (!beat.isAnimating || t >= 1) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      9 + 17 * t,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.9 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_Ripple old) => old.beat != beat || old.color != color;
}
