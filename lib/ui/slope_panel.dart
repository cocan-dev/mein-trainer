import 'package:material_ui/material_ui.dart';

import '../trainer/trainer_controller.dart';
import 'effort.dart';
import 'ride_trace.dart';

/// The road behind you, and the controls for the road under you.
class SlopePanel extends StatelessWidget {
  const SlopePanel({super.key, required this.trainer, required this.trace});

  final TrainerController trainer;
  final RideTrace trace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: Listenable.merge([trainer.slope, trainer.link]),
        builder: (context, _) {
          final slope = trainer.slope.value;
          final ready = trainer.link.value == LinkState.connected;
          return Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeSemantics(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _RoadPainter(trace)),
                      ),
                    ),
                    Align(
                      alignment: Alignment.topRight,
                      child: TextButton(
                        onPressed: ready ? () => trainer.setSlope(0) : null,
                        child: const Text('Flat road'),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Row(
                  children: [
                    _StepButton(
                      icon: Icons.remove,
                      label: 'Less steep',
                      onPressed: ready && slope > TrainerController.minSlope
                          ? () => trainer.changeSlope(
                              -TrainerController.slopeStep,
                            )
                          : null,
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${slope.toStringAsFixed(1)} %',
                          style: theme.textTheme.displayMedium?.copyWith(
                            color: slopeColor(slope),
                          ),
                        ),
                      ),
                    ),
                    _StepButton(
                      icon: Icons.add,
                      label: 'Steeper',
                      onPressed: ready && slope < TrainerController.maxSlope
                          ? () =>
                                trainer.changeSlope(TrainerController.slopeStep)
                          : null,
                    ),
                  ],
                ),
              ),
              Slider(
                value: slope,
                min: TrainerController.minSlope,
                max: TrainerController.maxSlope,
                onChanged: ready ? trainer.setSlope : null,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A side view of the last half minute, with the rider at the right end.
class _RoadPainter extends CustomPainter {
  _RoadPainter(this.trace) : super(repaint: trace);

  final RideTrace trace;

  /// The height range shown at least, so that a flat road looks flat.
  static const _minRange = 500.0;
  static const _rider = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    final heights = <double>[0];
    for (final slope in trace.road) {
      heights.add(heights.last + slope);
    }
    var low = heights.first;
    var high = heights.first;
    for (final h in heights) {
      if (h < low) low = h;
      if (h > high) high = h;
    }
    final range = high - low > _minRange ? high - low : _minRange;
    final scale = size.height * 0.6 / range;
    final step = (size.width - _rider * 2) / trace.road.length;
    Offset point(int i) => Offset(
      i * step,
      size.height * 0.55 - (heights[i] - (low + high) / 2) * scale,
    );

    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final ground = Paint()..isAntiAlias = false;
    for (var i = 0; i < trace.road.length; i++) {
      final a = point(i);
      final b = point(i + 1);
      final color = slopeColor(trace.road[i]);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b.dx, size.height)
          ..lineTo(a.dx, size.height)
          ..close(),
        ground..color = color.withValues(alpha: 0.22),
      );
      canvas.drawLine(a, b, line..color = color);
    }
    // The ground carries on under the rider to the edge.
    final end = point(trace.road.length);
    canvas.drawRect(
      Rect.fromLTRB(end.dx, end.dy, size.width, size.height),
      ground..color = slopeColor(trace.road.last).withValues(alpha: 0.22),
    );
    canvas.drawCircle(end, _rider, Paint()..color = const Color(0xffffffff));
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.trace != trace;
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Large on purpose: it is pressed mid-effort with sweaty hands.
    return IconButton.filledTonal(
      tooltip: label,
      iconSize: 36,
      padding: const EdgeInsets.all(14),
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }
}
