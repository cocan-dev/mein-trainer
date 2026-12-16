enum Sex { female, male }

/// What the app knows about the rider's body. Every part is optional.
class RiderProfile {
  const RiderProfile({this.sex, this.weightKg, this.age, this.maxHeartRate});

  /// Decides which riders there are to choose from.
  final Sex? sex;

  /// Makes a climb feel right: a heavier rider pushes harder.
  final double? weightKg;
  final int? age;

  /// As measured; wins over what the age suggests.
  final int? maxHeartRate;

  /// The maximum heart rate to work out zones from, or null when unknown.
  /// From the age it is an estimate: 208 - 0.7 x age (Tanaka).
  int? get zoneMaxHeartRate =>
      maxHeartRate ?? (age == null ? null : (208 - 0.7 * age!).round());
}
