/// Who the rider picked to see on the road.
class RiderChoice {
  const RiderChoice([this.look = 'w-climber', this.jersey]);

  /// The id of the drawn rider.
  final String look;

  /// A color as 0xAARRGGBB, or null for the rider's own jersey.
  final int? jersey;
}
