import 'package:material_ui/material_ui.dart';

import '../workouts/workout.dart';
import 'effort.dart';

/// The shape of a workout: one bar per step, as wide as it is long and as tall
/// as it is hard, with a line where the rider is.
class WorkoutChart extends StatelessWidget {
  const WorkoutChart(this.workout, {super.key, this.done, this.height = 40});

  final Workout workout;

  /// How much is behind the rider, from 0 to 1; null before starting.
  final double? done;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: RepaintBoundary(
          child: CustomPaint(painter: _Bars(workout, done)),
        ),
      ),
    );
  }
}

class _Bars extends CustomPainter {
  _Bars(this.workout, this.done);

  final Workout workout;
  final double? done;

  /// The tallest bar: this share of FTP, or this many watts on the test.
  static const _fullShare = 1.3;
  static const _fullWatts = 600.0;

  @override
  void paint(Canvas canvas, Size size) {
    final total = workout.duration.inSeconds;
    final bar = Paint();
    var at = 0.0;
    for (final step in workout.steps) {
      final width = size.width * step.duration.inSeconds / total;
      final share = step.share;
      final tall = share != null
          ? share / _fullShare
          : step.watts! / _fullWatts;
      // The test is in watts, so it has no zones to take colors from.
      bar.color = share != null
          ? powerZone((share * 100).round(), 100).color
          : powerZones[1].color;
      canvas.drawRect(
        Rect.fromLTWH(
          at,
          size.height * (1 - tall.clamp(0.05, 1)),
          width > 2 ? width - 1 : width,
          size.height * tall.clamp(0.05, 1),
        ),
        bar,
      );
      at += width;
    }
    final behind = done;
    if (behind == null) return;
    final x = size.width * behind.clamp(0, 1);
    canvas
      ..drawRect(
        Rect.fromLTRB(0, 0, x, size.height),
        Paint()..color = const Color(0x99080b26),
      )
      ..drawRect(
        Rect.fromLTWH(x - 1, 0, 2, size.height),
        Paint()..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_Bars old) => old.workout != workout || old.done != done;
}
