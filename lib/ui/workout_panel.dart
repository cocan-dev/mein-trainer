import 'package:material_ui/material_ui.dart';

import '../workouts/workout.dart';
import '../workouts/workout_runner.dart';
import 'format.dart';
import 'ride_hud.dart';
import 'workout_chart.dart';

/// Where the rider is in the workout: this step, the time left in it, the
/// shape of the whole and what comes next.
class WorkoutPanel extends StatelessWidget {
  const WorkoutPanel(this.runner, {super.key, this.scale = 1});

  final WorkoutRunner runner;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return ListenableBuilder(
      listenable: runner,
      builder: (context, _) {
        final small = hudStyle(
          14 * s,
          color: hudQuiet,
          weight: FontWeight.w500,
        );
        if (runner.done) {
          return Text(
            'Workout complete. Ride on, or end the ride.',
            style: hudStyle(16 * s, weight: FontWeight.w600),
          );
        }
        final workout = runner.workout;
        final next = runner.next;
        final total = workout.duration;
        return SizedBox(
          width: 290 * s,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IgnorePointer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatDuration(runner.stepLeft),
                      style: hudStyle(64 * s).copyWith(letterSpacing: -s),
                    ),
                    Text(
                      stepName(workout, runner.index),
                      style: hudStyle(19 * s, weight: FontWeight.w700),
                    ),
                    SizedBox(height: 10 * s),
                    WorkoutChart(
                      workout,
                      height: 34 * s,
                      done: 1 - runner.left.inSeconds / total.inSeconds,
                    ),
                    SizedBox(height: 8 * s),
                    Text(belowStep(runner), style: small),
                    if (runner.easedForHeart)
                      Padding(
                        padding: EdgeInsets.only(top: 4 * s),
                        child: Text(
                          'Heart rate too high: the target is lowered.',
                          style: hudStyle(
                            14 * s,
                            color: const Color(0xffff8a80),
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: 10 * s),
              if (workout.isTest)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0x33ffffff),
                    side: const BorderSide(color: Color(0x55ffffff)),
                  ),
                  onPressed: runner.finish,
                  child: const Text('I’m done'),
                )
              else
                HudKey(
                  label: next == null ? 'Finish' : 'Skip step',
                  icon: Icons.skip_next_rounded,
                  size: 48 * s,
                  onPressed: runner.skip,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// What comes after this step.
String belowStep(WorkoutRunner runner) {
  final next = runner.next;
  final effort = runner.effortPercent == 100
      ? ''
      : ' · at ${runner.effortPercent} %';
  if (next == null) return 'Last step$effort';
  final watts = (next.targetFor(runner.ftp) * runner.effortPercent / 100)
      .round();
  // The test goes on until the rider stops; its end is not worth counting.
  final left = runner.workout.isTest
      ? ''
      : ' · ${(runner.left.inSeconds / 60).ceil()} min left';
  return 'Next: ${next.name.toLowerCase()} at $watts W$left$effort';
}

/// "Work 2 of 3", counting the steps of the same name.
String stepName(Workout workout, int index) {
  final name = workout.steps[index].name;
  var number = 0;
  var total = 0;
  for (var i = 0; i < workout.steps.length; i++) {
    if (workout.steps[i].name != name) continue;
    total++;
    if (i <= index) number++;
  }
  if (total == 1) return name;
  // How far the ramp goes is up to the rider.
  return workout.isTest ? '$name $number' : '$name $number of $total';
}
