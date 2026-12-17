/// What the phone tells the TV during a ride, and how it is put into words.
library;

import '../rides/ride.dart';
import '../routes/race_face.dart';
import '../routes/route_track.dart';
import '../ui/coach.dart';
import '../ui/format.dart';
import '../weather/weather.dart';
import '../workouts/workout.dart';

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
        'home' => TvHomeNow._read(map),
        'start' => TvRideStart._read(map),
        'now' => TvRideNow._read(map),
        'end' => TvRideEnd._read(map),
        _ => null,
      };
    } on TypeError {
      return null;
    } on RangeError {
      return null;
    }
  }
}

/// How far the trainer is from being ridden.
enum TvTrainer { asleep, found, connected }

/// How things stand on the phone while nobody is riding, and who will ride.
class TvHomeNow extends TvMessage {
  const TvHomeNow({
    this.trainer = TvTrainer.asleep,
    this.rider = 'w-climber',
    this.jersey = 0xff27936d,
  });

  factory TvHomeNow._read(Map<String, dynamic> map) => TvHomeNow(
    trainer: TvTrainer.values.asNameMap()[map['trainer']] ?? TvTrainer.asleep,
    rider: map['rider'] as String,
    jersey: map['jersey'] as int,
  );

  final TvTrainer trainer;
  final String rider;
  final int jersey;

  @override
  Map<String, Object?> toJson() => {
    'is': 'home',
    'trainer': trainer.name,
    'rider': rider,
    'jersey': jersey,
  };

  @override
  bool operator ==(Object other) =>
      other is TvHomeNow &&
      other.trainer == trainer &&
      other.rider == rider &&
      other.jersey == jersey;

  @override
  int get hashCode => Object.hash(trainer, rider, jersey);
}

List<double> _doubles(Object? list) => [
  for (final n in list as List) (n as num).toDouble(),
];

/// A ride begins. A route ride brings its road, a workout its steps, and a
/// free ride neither.
class TvRideStart extends TvMessage {
  const TvRideStart({
    required this.name,
    this.spacing = 0,
    this.elevations = const [],
    this.headings = const [],
    this.rider = '',
    this.jersey = 0,
    this.steps = const [],
    this.sound,
  });

  factory TvRideStart.of(
    String name,
    RouteTrack track, {
    required String rider,
    required int jersey,
    String? sound,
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
      sound: sound,
    );
  }

  factory TvRideStart._read(Map<String, dynamic> map) {
    final elevations = _doubles(map['elevations']);
    final headings = _doubles(map['headings']);
    final spacing = (map['spacing'] as num).toDouble();
    if (elevations.isNotEmpty &&
        (elevations.length < 2 ||
            elevations.length != headings.length ||
            !(spacing > 0))) {
      throw TypeError();
    }
    return TvRideStart(
      name: map['name'] as String,
      spacing: spacing,
      elevations: elevations,
      headings: headings,
      rider: map['rider'] as String,
      jersey: map['jersey'] as int,
      sound: map['sound'] as String?,
      steps: [
        for (final s in map['steps'] as List)
          if (s[3] != null)
            WorkoutStep.watts(
              s[0] as String,
              Duration(seconds: s[1] as int),
              s[3] as int,
            )
          else
            WorkoutStep(
              s[0] as String,
              Duration(seconds: s[1] as int),
              (s[2] as num).toDouble(),
            ),
      ],
    );
  }

  final String name;
  final double spacing;
  final List<double> elevations;
  final List<double> headings;
  final String rider;
  final int jersey;

  /// Empty except in a workout.
  final List<WorkoutStep> steps;

  /// What the rider wants to hear, as the phone keeps it, so that the TV
  /// makes the same sound. Null from a phone that does not say.
  final String? sound;

  /// Null except on a route.
  RouteTrack? get track => elevations.isEmpty
      ? null
      : RouteTrack(
          spacing: spacing,
          elevations: elevations,
          headings: headings,
        );

  @override
  Map<String, Object?> toJson() => {
    'is': 'start',
    'name': name,
    'spacing': spacing,
    'elevations': elevations,
    'headings': headings,
    'rider': rider,
    'jersey': jersey,
    'sound': sound,
    'steps': [
      for (final s in steps) [s.name, s.duration.inSeconds, s.share, s.watts],
    ],
  };
}

/// Another rider on the road: a made-up one, or the best ride of another day.
/// The speed is in km/h, and null from a phone that does not say.
typedef TvRider = ({
  String look,
  int jersey,
  double lane,
  String tag,
  bool faded,
  double distance,
  double? speed,
});

/// A draft zone on the road: behind which of the others, in what color and how
/// strongly.
typedef TvZone = ({int of, int color, double strength});

/// Where a workout stands, in the words the phone uses for it.
typedef TvWorkout = ({
  String title,
  String? left,
  String? below,
  double done,
  int? target,
  String? warning,
});

/// How the ride stands at this moment.
class TvRideNow extends TvMessage {
  const TvRideNow({
    required this.distance,
    required this.seconds,
    required this.speed,
    required this.paused,
    this.slope = 0,
    this.watts,
    this.heart,
    this.cadence,
    this.ftp,
    this.maxHeartRate,
    this.others = const [],
    this.pose = 'rolling',
    this.weather,
    this.news,
    this.cheer,
    this.chase = const [],
    this.trouble,
    this.workout,
    this.recording = false,
    this.near = false,
    this.race,
    this.zone,
    this.box,
  });

  factory TvRideNow._read(Map<String, dynamic> map) {
    final weather = map['weather'] as List?;
    final workout = map['workout'] as List?;
    return TvRideNow(
      distance: (map['distance'] as num).toDouble(),
      seconds: (map['seconds'] as num).toDouble(),
      speed: (map['speed'] as num).toDouble(),
      paused: map['paused'] as bool,
      slope: (map['slope'] as num).toDouble(),
      watts: map['watts'] as int?,
      heart: map['heart'] as int?,
      cadence: map['cadence'] as int?,
      ftp: map['ftp'] as int?,
      maxHeartRate: map['maxHeartRate'] as int?,
      others: [
        for (final o in map['others'] as List)
          (
            look: o[0] as String,
            jersey: o[1] as int,
            lane: (o[2] as num).toDouble(),
            tag: o[3] as String,
            faded: o[4] as bool,
            distance: (o[5] as num).toDouble(),
            speed: (o as List).length > 6 ? (o[6] as num?)?.toDouble() : null,
          ),
      ],
      pose: map['pose'] as String,
      weather: weather == null
          ? null
          : Weather(
              temperature: (weather[0] as num).toDouble(),
              windKmh: (weather[1] as num).toDouble(),
              windFrom: (weather[2] as num).toDouble(),
              sky: Sky.values[weather[3] as int],
              strength: weather[4] as int,
              night: weather[5] as bool,
            ),
      news: map['news'] as String?,
      cheer: Cheer.fromJson(map['cheer']),
      chase: (map['chase'] as List).cast<String>().toList(),
      trouble: map['trouble'] as String?,
      workout: workout == null
          ? null
          : (
              title: workout[0] as String,
              left: workout[1] as String?,
              below: workout[2] as String?,
              done: (workout[3] as num).toDouble(),
              target: workout[4] as int?,
              warning: workout[5] as String?,
            ),
      recording: map['recording'] as bool? ?? false,
      near: map['near'] as bool? ?? false,
      race: switch (map['race']) {
        final Map<String, dynamic> race => RaceFace.fromJson(race),
        _ => null,
      },
      zone: switch (map['zone']) {
        [final int of, final int color, final num strength] => (
          of: of,
          color: color,
          strength: strength.toDouble(),
        ),
        _ => null,
      },
      box: (map['box'] as num?)?.toDouble(),
    );
  }

  /// Metres along the route, or ridden so far without one.
  final double distance;
  final double seconds;

  /// In km/h.
  final double speed;
  final bool paused;

  /// In percent. A route ride takes it from the road instead.
  final double slope;
  final int? watts;
  final int? heart;
  final int? cadence;
  final int? ftp;
  final int? maxHeartRate;
  final List<TvRider> others;

  /// How the rider is moving, as the name of a pose.
  final String pose;

  /// Null without weather, or with the weather switched off.
  final Weather? weather;

  /// Something that just happened: "You passed Tom!"
  final String? news;

  /// What the coach is saying to the rider, if anything.
  final Cheer? cheer;

  /// How the ride compares with the best one, and who is next to be caught.
  final List<String> chase;

  /// What is wrong with the trainer, if anything.
  final String? trouble;
  final TvWorkout? workout;
  final bool recording;

  /// Whether the phone shows the next kilometre instead of the whole route.
  final bool near;

  /// Null except in a race.
  final RaceFace? race;
  final TvZone? zone;

  /// Metres into the route at which a penalty box stands.
  final double? box;

  @override
  Map<String, Object?> toJson() => {
    'is': 'now',
    'distance': distance,
    'seconds': seconds,
    'speed': speed,
    'paused': paused,
    'slope': slope,
    'watts': watts,
    'heart': heart,
    'cadence': cadence,
    'ftp': ftp,
    'maxHeartRate': maxHeartRate,
    'others': [
      for (final o in others)
        [o.look, o.jersey, o.lane, o.tag, o.faded, o.distance, o.speed],
    ],
    'pose': pose,
    'weather': switch (weather) {
      null => null,
      final w => [
        w.temperature,
        w.windKmh,
        w.windFrom,
        w.sky.index,
        w.strength,
        w.night,
      ],
    },
    'news': news,
    'cheer': cheer?.toJson(),
    'chase': chase,
    'trouble': trouble,
    'workout': switch (workout) {
      null => null,
      final w => [w.title, w.left, w.below, w.done, w.target, w.warning],
    },
    'recording': recording,
    'near': near,
    'race': race?.toJson(),
    'zone': switch (zone) {
      null => null,
      final z => [z.of, z.color, z.strength],
    },
    'box': box,
  };
}

/// The ride is over. A saved one comes with its figures, for the TV to show.
class TvRideEnd extends TvMessage {
  const TvRideEnd([this.summary = const []]);

  factory TvRideEnd.of(Ride? ride) {
    if (ride == null) return const TvRideEnd();
    return TvRideEnd([
      ('Moving time', formatDuration(ride.movingTime)),
      ('Distance', '${formatKm(ride.distanceM)} km'),
      if (ride.averagePowerW case final w?) ('Average power', '$w W'),
      if (ride.maxPowerW case final w?) ('Highest power', '$w W'),
      if (ride.averageCadenceRpm case final c?) ('Average cadence', '$c rpm'),
      if (ride.maxCadenceRpm case final c?) ('Highest cadence', '$c rpm'),
      ('Average speed', '${ride.averageSpeedKmh.toStringAsFixed(1)} km/h'),
      if (ride.averageHeartRate case final h?) ('Average heart rate', '$h bpm'),
      if (ride.maxHeartRate case final h?) ('Highest heart rate', '$h bpm'),
    ]);
  }

  factory TvRideEnd._read(Map<String, dynamic> map) => TvRideEnd([
    for (final row in map['summary'] as List)
      (row[0] as String, row[1] as String),
  ]);

  final List<(String, String)> summary;

  @override
  Map<String, Object?> toJson() => {
    'is': 'end',
    'summary': [
      for (final (label, value) in summary) [label, value],
    ],
  };
}
