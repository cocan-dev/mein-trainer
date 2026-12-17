/// The coach: now and then a few words for the rider, as a trainer would call
/// out. The house goat says it, or a line at the top, or a big shout, picked at
/// random.
library;

import 'dart:math';

/// How a cheer is shown.
enum CheerStyle {
  /// The goat leans in with a speech bubble.
  goat,

  /// A quiet line near the top, like the news of a passing rider.
  line,

  /// Big words over the road.
  shout,
}

/// A few words for the rider, and how to show them.
class Cheer {
  const Cheer({required this.text, required this.shout, required this.style});

  /// The whole sentence, and a short cry for the big style.
  final String text;
  final String shout;
  final CheerStyle style;

  /// For the message to the TV.
  List<String> toJson() => [style.name, text, shout];

  static Cheer? fromJson(Object? json) {
    if (json case [final String style, final String text, final String shout]) {
      final known = CheerStyle.values.asNameMap()[style];
      if (known != null) return Cheer(text: text, shout: shout, style: known);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is Cheer &&
      other.text == text &&
      other.shout == shout &&
      other.style == style;

  @override
  int get hashCode => Object.hash(text, shout, style);
}

/// What the rider is doing, as far as the coach cares.
class RideState {
  const RideState({
    required this.running,
    required this.pedaling,
    this.kmh = 0,
    this.grade = 0,
    this.done,
    this.left,
  });

  /// The ride is on: not paused, not over.
  final bool running;

  /// The legs are turning now.
  final bool pedaling;

  final double kmh;

  /// The slope in percent.
  final double grade;

  /// How much of the route is ridden, 0 to 1, and how many meters are left, when
  /// the ride has an end.
  final double? done;
  final double? left;
}

/// A thing the coach has something to say about.
enum _Moment {
  waiting,
  stopped,
  climbing,
  descending,
  steady,
  halfway,
  nearEnd,
  lastStretch,
}

/// The words, each with its short cry.
const _words = <_Moment, List<(String, String)>>{
  _Moment.waiting: [
    ('Come on, a few turns and we roll.', 'Pedal!'),
    ('Just one turn. Then another.', 'Go!'),
    ('The road is waiting for you.', 'Roll!'),
    ('Legs up. Let’s go.', 'Go, go, go!'),
    ('I could grow old here. Pedal!', 'Move!'),
  ],
  _Moment.stopped: [
    ('Don’t stop now. Your legs are warm.', 'Keep going!'),
    ('Get back on it. You can do this.', 'Come on!'),
    ('Breathe, then pedal again.', 'Again!'),
    ('Only a short break. Then go.', 'Go!'),
  ],
  _Moment.climbing: [
    ('Steady now. Find your rhythm.', 'Steady!'),
    ('Every climb ends. This one too.', 'Stay on it!'),
    ('Small turns. Breathe.', 'Breathe!'),
    ('Look up the road. You are getting there.', 'Almost!'),
  ],
  _Moment.descending: [
    ('Free speed. Enjoy it.', 'Whee!'),
    ('Let it roll. Keep your legs loose.', 'Fly!'),
  ],
  _Moment.steady: [
    ('Nice rhythm. Keep it there.', 'Smooth!'),
    ('Strong legs today.', 'Strong!'),
    ('You look good out there.', 'Yes!'),
    ('This is the way to ride.', 'Yes!'),
  ],
  _Moment.halfway: [('Halfway. The rest is yours.', 'Halfway!')],
  _Moment.nearEnd: [('Last 500 meters. Nearly there.', '500 to go!')],
  _Moment.lastStretch: [('Almost there. Everything you have!', 'Sprint!')],
};

/// Decides when the rider hears something. It speaks rarely, never twice at
/// once, never while paused, and never says the same thing, or shows it the
/// same way, twice in a row.
class Coach {
  Coach({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// How long a cheer stays, and the least time from one to the next.
  static const stays = 4.0;
  static const gap = 12.0;

  /// How long the legs stand still before the first nudge, at the start and
  /// later in the ride.
  static const waitsAtStart = 5.0;
  static const waitsLater = 4.0;

  /// How often the rider is cheered for a thing that goes on.
  static const _every = {
    _Moment.climbing: 45.0,
    _Moment.descending: 60.0,
    _Moment.steady: 90.0,
  };

  Cheer? _now;
  double _shown = 0;
  double _quiet = gap;
  double _still = 0;
  bool _pedaled = false;
  CheerStyle? _lastStyle;
  (String, String)? _lastWords;
  final _since = <_Moment, double>{};
  final _said = <_Moment>{};

  /// What to show now, [dt] seconds after the last time.
  Cheer? follow(RideState state, double dt) {
    if (!state.running) {
      // Nothing is said over a pause, and the count starts over after it.
      _now = null;
      _still = 0;
      return null;
    }
    _quiet += dt;
    for (final moment in _Moment.values) {
      _since[moment] = (_since[moment] ?? 0) + dt;
    }
    if (state.pedaling) {
      _still = 0;
      _pedaled = true;
    } else {
      _still += dt;
    }
    if (_now != null) {
      _shown += dt;
      if (_shown >= stays) _now = null;
      return _now;
    }
    if (_quiet < gap) return null;
    final moment = _moment(state);
    if (moment == null) return null;
    return _say(moment);
  }

  _Moment? _moment(RideState state) {
    final left = state.left;
    final done = state.done;
    // The milestones need the rider to have started, and a later one makes an
    // earlier one pointless.
    if (_pedaled && state.pedaling) {
      if (left != null && left <= 100 && !_said.contains(_Moment.lastStretch)) {
        _said.addAll([_Moment.lastStretch, _Moment.nearEnd, _Moment.halfway]);
        return _Moment.lastStretch;
      }
      if (left != null && left <= 500 && !_said.contains(_Moment.nearEnd)) {
        _said.addAll([_Moment.nearEnd, _Moment.halfway]);
        return _Moment.nearEnd;
      }
      if (done != null && done >= 0.5 && !_said.contains(_Moment.halfway)) {
        _said.add(_Moment.halfway);
        return _Moment.halfway;
      }
    }
    if (!state.pedaling) {
      final waits = _pedaled ? waitsLater : waitsAtStart;
      if (_still < waits) return null;
      return _pedaled ? _Moment.stopped : _Moment.waiting;
    }
    if (state.grade >= 3 && _due(_Moment.climbing)) return _Moment.climbing;
    if (state.grade <= -3 && state.kmh > 25 && _due(_Moment.descending)) {
      return _Moment.descending;
    }
    if (_due(_Moment.steady)) return _Moment.steady;
    return null;
  }

  /// Whether it is time to cheer for [moment] again. A first time counts from
  /// the start of the ride, so a cheer does not come the moment the legs turn.
  bool _due(_Moment moment) => _since[moment]! >= _every[moment]!;

  Cheer _say(_Moment moment) {
    final all = _words[moment]!;
    final choices = [
      for (final line in all)
        if (line != _lastWords || all.length == 1) line,
    ];
    final (text, shout) = choices[_random.nextInt(choices.length)];
    final styles = [
      for (final style in CheerStyle.values)
        if (style != _lastStyle) style,
    ];
    final style = styles[_random.nextInt(styles.length)];
    _lastWords = (text, shout);
    _lastStyle = style;
    // Whatever was said, the rider has just been cheered: the others wait too.
    _since[moment] = 0;
    _since[_Moment.steady] = 0;
    _quiet = 0;
    _shown = 0;
    return _now = Cheer(text: text, shout: shout, style: style);
  }
}
