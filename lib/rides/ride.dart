/// A recorded ride: one sample per second.
library;

/// The values at one moment of a ride.
class RideSample {
  const RideSample({
    required this.time,
    this.powerW,
    this.cadenceRpm,
    this.speedKmh,
    required this.distanceM,
    required this.slopePercent,
    this.afterPause = false,
    this.heartRateBpm,
  });

  final DateTime time;
  final int? powerW;
  final int? cadenceRpm;
  final double? speedKmh;
  final double distanceM;
  final double slopePercent;

  /// Null without a strap.
  final int? heartRateBpm;

  /// The first sample recorded after the rider paused.
  final bool afterPause;

  bool get moving => (speedKmh ?? 0) > 0 || (powerW ?? 0) > 0;
}

/// How a ride was ridden.
enum RideKind { free, workout, route }

/// What a ride was, to tell it apart later.
typedef RideLabel = ({RideKind kind, String name});

class Ride {
  /// Standing still before the first and after the last pedal stroke is not
  /// part of the ride.
  Ride(this.id, List<RideSample> samples, {this.saved = true, this.label})
    : samples = _trim(samples);

  /// Null for rides from before they were labelled.
  final RideLabel? label;

  /// Samples further apart than this had a dropout between them.
  static const _maxGap = Duration(milliseconds: 2500);

  final String id;

  /// False until the rider chooses to keep the recording.
  final bool saved;
  final List<RideSample> samples;

  bool get isEmpty => samples.isEmpty;

  DateTime get start => samples.first.time;
  DateTime get end => samples.last.time;
  Duration get elapsed => end.difference(start);
  double get distanceM => isEmpty ? 0 : samples.last.distanceM;

  Duration get movingTime {
    var total = Duration.zero;
    for (var i = 1; i < samples.length; i++) {
      final gap = samples[i].time.difference(samples[i - 1].time);
      if (samples[i - 1].moving && !samples[i].afterPause && gap <= _maxGap) {
        total += gap;
      }
    }
    // The timer ticks a few milliseconds off each second, so 14 seconds can add
    // up to 13.999, which would be shown as 13.
    return Duration(seconds: (total.inMilliseconds / 1000).round());
  }

  /// Includes coasting, but not standing still.
  int? get averagePowerW => _average([
    for (final s in samples)
      if (s.moving) ?s.powerW,
  ]);

  int? get maxPowerW => _max([for (final s in samples) ?s.powerW]);

  /// Only while the pedals turn.
  int? get averageCadenceRpm => _average([
    for (final s in samples)
      if ((s.cadenceRpm ?? 0) > 0) s.cadenceRpm!,
  ]);

  int? get maxCadenceRpm => _max([for (final s in samples) ?s.cadenceRpm]);

  int? get averageHeartRate =>
      _average([for (final s in samples) ?s.heartRateBpm]);

  int? get maxHeartRate => _max([for (final s in samples) ?s.heartRateBpm]);

  double get maxSpeedKmh =>
      samples.fold(0, (max, s) => (s.speedKmh ?? 0) > max ? s.speedKmh! : max);

  double get averageSpeedKmh {
    final seconds = movingTime.inMilliseconds / 1000;
    return seconds == 0 ? 0 : distanceM / seconds * 3.6;
  }

  static List<RideSample> _trim(List<RideSample> samples) {
    final first = samples.indexWhere((s) => s.moving);
    if (first < 0) return const [];
    final last = samples.lastIndexWhere((s) => s.moving);
    return List.unmodifiable(samples.sublist(first, last + 1));
  }

  static int? _average(List<int> values) => values.isEmpty
      ? null
      : (values.reduce((a, b) => a + b) / values.length).round();

  static int? _max(List<int> values) =>
      values.isEmpty ? null : values.reduce((a, b) => a > b ? a : b);
}
