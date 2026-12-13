/// Which movement the drawn rider makes. The trainer cannot tell whether you
/// stand, so this goes by what you do: power, leg speed and the slope. Slope
/// alone never makes the rider stand up.
library;

import 'rider_art.dart';

/// From this slope on, in percent, riding counts as climbing.
const climbingGrade = 3.0;

/// Below this many turns a minute the legs count as still.
const _still = 20;

/// Uphill and slower than this, the rider is out of the saddle.
const _labouring = 65;

/// Parts of the threshold power: an all-out effort, and a hard push uphill.
const _sprint = 1.5;
const _push = 1.1;

/// Stands in for a threshold power that was never measured or typed in.
const _guessedFtp = 200;

/// The movement that fits. [rpm] is null when the trainer does not tell it.
Pose poseFor({
  required int watts,
  required int? rpm,
  required double kmh,
  required double grade,
  int? ftp,
}) {
  final pedaling = rpm == null ? watts > 0 : rpm >= _still;
  if (!pedaling) return kmh > 20 ? Pose.tucked : Pose.rolling;
  final threshold = ftp ?? _guessedFtp;
  if (watts >= _sprint * threshold) return Pose.sprinting;
  if (grade < climbingGrade) return Pose.rolling;
  final slowLegs = rpm != null && rpm < _labouring;
  return slowLegs || watts >= _push * threshold ? Pose.standing : Pose.climbing;
}

/// Changes the movement only once another has been wanted for a while, so that
/// the rider does not flicker between two of them.
class PoseHold {
  Pose pose = Pose.rolling;
  Pose _wanted = Pose.rolling;
  double _seconds = 0;

  /// Told what fits now, [dt] seconds after the last time. Without time passing,
  /// as when animations are off, it follows at once.
  Pose follow(Pose wanted, double dt) {
    if (wanted != _wanted) {
      _wanted = wanted;
      _seconds = 0;
    }
    _seconds += dt;
    // A sprint is over too soon to wait long for it.
    final patience = wanted == Pose.sprinting ? 0.4 : 1.5;
    if (dt == 0 || _seconds >= patience) pose = wanted;
    return pose;
  }
}
