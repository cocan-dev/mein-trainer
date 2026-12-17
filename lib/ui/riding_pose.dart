/// Which movement the drawn rider makes. The trainer cannot tell whether you
/// stand, so this goes by what you do: power, leg speed and the slope. Slope
/// alone never makes the rider stand up.
library;

import 'dart:math';

import 'rider_art.dart';

/// From this slope on, in percent, riding counts as climbing.
const climbingGrade = 3.0;

/// Below this many turns a minute the legs count as still.
const _still = 20;

/// Below this speed, in km/h, a rider who is not pedaling has stopped, and puts
/// a foot down.
const _stopped = 1.5;

/// Uphill and slower than this, the rider is out of the saddle.
const _labouring = 65;

/// Parts of the threshold power: an all-out effort, and a hard push uphill.
const _sprint = 1.5;
const _push = 1.1;

/// Stands in for a threshold power that was never measured or typed in.
const _guessedFtp = 200;

/// Whether the legs are turning. Without a leg speed from the trainer, power
/// tells.
bool isPedaling({required int watts, required int? rpm}) =>
    rpm == null ? watts > 0 : rpm >= _still;

/// The movement that fits. [rpm] is null when the trainer does not tell it.
Pose poseFor({
  required int watts,
  required int? rpm,
  required double kmh,
  required double grade,
  int? ftp,
}) {
  final pedaling = isPedaling(watts: watts, rpm: rpm);
  if (!pedaling) {
    if (kmh < _stopped) return Pose.waiting;
    return kmh > 20 ? Pose.tucked : Pose.rolling;
  }
  final threshold = ftp ?? _guessedFtp;
  if (watts >= _sprint * threshold) return Pose.sprinting;
  if (grade < climbingGrade) return Pose.rolling;
  final slowLegs = rpm != null && rpm < _labouring;
  return slowLegs || watts >= _push * threshold ? Pose.standing : Pose.climbing;
}

/// Changes the movement only once another has been wanted for a while, so that
/// the rider does not flicker between two of them.
class PoseHold {
  PoseHold({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Starts waiting, as the rider does at the line.
  Pose pose = Pose.waiting;
  Pose _wanted = Pose.waiting;
  double _seconds = 0;

  /// How long the waiting movement has gone on, and the one before it.
  double _spell = 0;
  Pose _last = Pose.waiting;

  /// Told what fits now, [dt] seconds after the last time. Without time passing,
  /// as when animations are off, it follows at once.
  Pose follow(Pose wanted, double dt) {
    if (wanted != _wanted) {
      _wanted = wanted;
      _seconds = 0;
    }
    _seconds += dt;
    // A sprint is over too soon to wait long for it, and pedaling again after
    // a stop should not be met with a foot still on the ground.
    final patience = wanted == Pose.sprinting || pose.waits ? 0.4 : 1.5;
    if (dt == 0 || _seconds >= patience) {
      if (wanted == Pose.waiting) {
        _wait(dt);
      } else {
        pose = wanted;
      }
    }
    return pose;
  }

  /// Stopped, the rider does one thing after another, never the same twice in
  /// a row: just standing there, looking about, having a drink.
  void _wait(double dt) {
    if (pose.waits) {
      _spell += dt;
      if (_spell < pose.spell) return;
    }
    final others = [
      for (final p in Pose.values)
        if (p.waits && p != _last) p,
    ];
    pose = _last = others[_random.nextInt(others.length)];
    _spell = 0;
  }
}
