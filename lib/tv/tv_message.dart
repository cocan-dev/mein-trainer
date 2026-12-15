/// What the phone tells the TV during a ride, and how it is put into words.
library;

import '../routes/route_track.dart';

/// The port on which the TV app's service answers, also while the TV is off.
const tvWakePort = 47800;

/// The port on which the TV app takes a ride while it is on screen.
const tvRidePort = 47802;

sealed class TvMessage {
  const TvMessage();

  Map<String, Object?> toJson();

  /// Null for anything that is not a message this version knows.
  static TvMessage? fromJson(Object? json) {
    try {
      final map = json as Map<String, dynamic>;
      return switch (map['is']) {
        'start' => TvRideStart._read(map),
        'now' => TvRideNow._read(map),
        'end' => const TvRideEnd(),
        _ => null,
      };
    } on TypeError {
      return null;
    }
  }
}

List<double> _doubles(Object? list) => [
  for (final n in list as List) (n as num).toDouble(),
];

/// A ride begins: the road, and who rides it.
class TvRideStart extends TvMessage {
  const TvRideStart({
    required this.name,
    required this.spacing,
    required this.elevations,
    required this.headings,
    required this.rider,
    required this.jersey,
    this.ftp,
    this.maxHeartRate,
  });

  factory TvRideStart.of(
    String name,
    RouteTrack track, {
    required String rider,
    required int jersey,
    int? ftp,
    int? maxHeartRate,
  }) {
    double short(double n) => (n * 1000).roundToDouble() / 1000;
    final count = (track.length / track.spacing).round() + 1;
    return TvRideStart(
      name: name,
      spacing: track.spacing,
      elevations: [
        for (var i = 0; i < count; i++)
          short(track.elevation(i * track.spacing)),
      ],
      headings: [
        for (var i = 0; i < count; i++) short(track.heading(i * track.spacing)),
      ],
      rider: rider,
      jersey: jersey,
      ftp: ftp,
      maxHeartRate: maxHeartRate,
    );
  }

  factory TvRideStart._read(Map<String, dynamic> map) {
    final elevations = _doubles(map['elevations']);
    final headings = _doubles(map['headings']);
    final spacing = (map['spacing'] as num).toDouble();
    if (elevations.length < 2 ||
        elevations.length != headings.length ||
        !(spacing > 0)) {
      throw TypeError();
    }
    return TvRideStart(
      name: map['name'] as String,
      spacing: spacing,
      elevations: elevations,
      headings: headings,
      rider: map['rider'] as String,
      jersey: map['jersey'] as int,
      ftp: map['ftp'] as int?,
      maxHeartRate: map['maxHeartRate'] as int?,
    );
  }

  final String name;
  final double spacing;
  final List<double> elevations;
  final List<double> headings;
  final String rider;
  final int jersey;
  final int? ftp;
  final int? maxHeartRate;

  RouteTrack get track =>
      RouteTrack(spacing: spacing, elevations: elevations, headings: headings);

  @override
  Map<String, Object?> toJson() => {
    'is': 'start',
    'name': name,
    'spacing': spacing,
    'elevations': elevations,
    'headings': headings,
    'rider': rider,
    'jersey': jersey,
    'ftp': ftp,
    'maxHeartRate': maxHeartRate,
  };
}

/// Another rider on the road: a made-up one, or the best ride of another day.
typedef TvRider = ({
  String look,
  int jersey,
  double lane,
  String tag,
  bool faded,
  double distance,
});

/// How the ride stands at this moment.
class TvRideNow extends TvMessage {
  const TvRideNow({
    required this.distance,
    required this.seconds,
    required this.speed,
    required this.paused,
    this.watts,
    this.heart,
    this.cadence,
    this.others = const [],
  });

  factory TvRideNow._read(Map<String, dynamic> map) => TvRideNow(
    distance: (map['distance'] as num).toDouble(),
    seconds: (map['seconds'] as num).toDouble(),
    speed: (map['speed'] as num).toDouble(),
    paused: map['paused'] as bool,
    watts: map['watts'] as int?,
    heart: map['heart'] as int?,
    cadence: map['cadence'] as int?,
    others: [
      for (final o in map['others'] as List)
        (
          look: o[0] as String,
          jersey: o[1] as int,
          lane: (o[2] as num).toDouble(),
          tag: o[3] as String,
          faded: o[4] as bool,
          distance: (o[5] as num).toDouble(),
        ),
    ],
  );

  /// Metres along the route.
  final double distance;
  final double seconds;

  /// In km/h.
  final double speed;
  final bool paused;
  final int? watts;
  final int? heart;
  final int? cadence;
  final List<TvRider> others;

  @override
  Map<String, Object?> toJson() => {
    'is': 'now',
    'distance': distance,
    'seconds': seconds,
    'speed': speed,
    'paused': paused,
    'watts': watts,
    'heart': heart,
    'cadence': cadence,
    'others': [
      for (final o in others)
        [o.look, o.jersey, o.lane, o.tag, o.faded, o.distance],
    ],
  };
}

/// The ride is over; the TV goes back to waiting.
class TvRideEnd extends TvMessage {
  const TvRideEnd();

  @override
  Map<String, Object?> toJson() => {'is': 'end'};
}
