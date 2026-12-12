/// What a workout is, and the ready-made ones.
library;

/// A stretch of a workout with one target.
class WorkoutStep {
  /// The target as a share of the rider's FTP.
  const WorkoutStep(this.name, this.duration, double this.share) : watts = null;

  /// The target in watts whatever the FTP, for finding the FTP.
  const WorkoutStep.watts(this.name, this.duration, int this.watts)
    : share = null;

  final String name;
  final Duration duration;
  final double? share;
  final int? watts;

  /// Before the rider eases or hardens anything.
  double targetFor(int ftp) => watts?.toDouble() ?? share! * ftp;
}

class Workout {
  const Workout(this.name, this.about, this.steps, {this.isTest = false});

  final String name;
  final String about;
  final List<WorkoutStep> steps;

  /// The fitness test climbs until the rider gives up.
  final bool isTest;

  Duration get duration =>
      steps.fold(Duration.zero, (total, step) => total + step.duration);
}

const _warmUp = 'Warm up';
const _ride = 'Ride';
const _work = 'Work';
const _rest = 'Rest';
const _coolDown = 'Cool down';

WorkoutStep _minutes(String name, int minutes, double share) =>
    WorkoutStep(name, Duration(minutes: minutes), share);

WorkoutStep _seconds(String name, int seconds, double share) =>
    WorkoutStep(name, Duration(seconds: seconds), share);

/// [work] the given number of times, with [rest] between.
List<WorkoutStep> _intervals(int times, WorkoutStep work, WorkoutStep rest) => [
  for (var i = 0; i < times; i++) ...[if (i > 0) rest, work],
];

final _start = [_minutes(_warmUp, 5, 0.5), _minutes(_warmUp, 5, 0.68)];
final _end = _minutes(_coolDown, 5, 0.45);

final workouts = <Workout>[
  Workout('Easy spin', 'Loose legs, the day after a hard one.', [
    _minutes(_warmUp, 5, 0.5),
    _minutes(_ride, 20, 0.6),
    _end,
  ]),
  Workout('Endurance', 'A steady effort you can talk through.', [
    ..._start,
    _minutes(_ride, 30, 0.7),
    _end,
  ]),
  Workout('Sweet spot', 'Three times ten minutes, firmly uncomfortable.', [
    ..._start,
    ..._intervals(3, _minutes(_work, 10, 0.9), _minutes(_rest, 5, 0.55)),
    _end,
  ]),
  Workout('Threshold', 'Three times eight minutes at your FTP.', [
    ..._start,
    ..._intervals(3, _minutes(_work, 8, 1.0), _minutes(_rest, 4, 0.55)),
    _end,
  ]),
  Workout('VO2 max', 'Five times three minutes, very hard.', [
    ..._start,
    ..._intervals(5, _minutes(_work, 3, 1.15), _minutes(_rest, 3, 0.5)),
    _end,
  ]),
  Workout('30/30s', 'Two sets of short sprints with short rests.', [
    ..._start,
    for (var set = 0; set < 2; set++) ...[
      if (set > 0) _minutes(_rest, 5, 0.5),
      for (var i = 0; i < 10; i++) ...[
        _seconds(_work, 30, 1.25),
        _seconds(_rest, 30, 0.5),
      ],
    ],
    _end,
  ]),
];

/// A ramp: 20 W more every minute until the rider cannot hold it.
final rampTest = Workout(
  'Fitness test',
  'Finds your FTP. It gets harder every minute until you cannot go on.',
  [
    const WorkoutStep.watts(_warmUp, Duration(minutes: 5), 80),
    for (var watts = 100; watts <= 600; watts += 20)
      WorkoutStep.watts('Ramp', const Duration(minutes: 1), watts),
  ],
  isTest: true,
);
