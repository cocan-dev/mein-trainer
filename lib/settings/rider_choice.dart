import 'rider_profile.dart';

/// Who the rider picked to see on the road.
class RiderChoice {
  const RiderChoice([this.look = 'w-climber', this.jersey]);

  /// The id of the drawn rider.
  final String look;

  /// A color as 0xAARRGGBB, or null for the rider's own jersey.
  final int? jersey;

  /// The same kind of rider and the same jersey, as a woman or a man. Unchanged
  /// while the sex is not known.
  RiderChoice forSex(Sex? sex) => switch (sex) {
    null => this,
    Sex.female => RiderChoice(look.replaceFirst('m-', 'w-'), jersey),
    Sex.male => RiderChoice(look.replaceFirst('w-', 'm-'), jersey),
  };
}
