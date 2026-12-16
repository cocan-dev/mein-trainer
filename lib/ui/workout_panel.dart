import 'package:material_ui/material_ui.dart';

import '../workouts/workout.dart';
import '../workouts/workout_runner.dart';
import 'format.dart';
import 'workout_chart.dart';

/// Where the rider is in the workout: this step, the time left in it, the
/// shape of the whole and what comes next.
class WorkoutPanel extends StatelessWidget {
  const WorkoutPanel(this.runner, {super.key});

  final WorkoutRunner runner;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      decoration: BoxDecoration(
        color: const Color(0xff080b26).withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListenableBuilder(
        listenable: runner,
        builder: (context, _) {
          const small = TextStyle(color: Color(0xffc9c6e8), fontSize: 13);
          if (runner.done) {
            return const Padding(
              padding: EdgeInsets.only(bottom: 6, right: 8),
              child: Text(
                'Workout complete. Ride on, or end the ride.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
            );
          }
          final workout = runner.workout;
          final next = runner.next;
          final total = workout.duration;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        stepName(workout, runner.index),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      formatDuration(runner.stepLeft),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: WorkoutChart(
                  workout,
                  height: 32,
                  done: 1 - runner.left.inSeconds / total.inSeconds,
                ),
              ),
              Row(
                children: [
                  Expanded(child: Text(belowStep(runner), style: small)),
                  if (workout.isTest)
                    TextButton(
                      onPressed: runner.finish,
                      child: const Text('I’m done'),
                    )
                  else
                    IconButton(
                      tooltip: next == null ? 'Finish' : 'Skip step',
                      color: Colors.white,
                      icon: const Icon(Icons.skip_next),
                      onPressed: runner.skip,
                    ),
                ],
              ),
              if (runner.easedForHeart)
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Heart rate too high: the target is lowered.',
                    style: TextStyle(color: Color(0xffff8a80), fontSize: 13),
                  ),
                ),
            ],
          );
        },
      ),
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
