/// A race on a route: other riders, the drafting rule, cards and the time they
/// cost.
library;

import 'dart:math';

import 'route_ride.dart';
import 'route_track.dart';

/// Whose rules a race is ridden by. Penalties are those for amateurs.
enum RaceRules {
  sprint('Sprint', Duration(seconds: 30), 2),
  olympic('Olympic', Duration(minutes: 1), 2),
  half('Half distance', Duration(minutes: 2), 3),
  full('Full distance', Duration(minutes: 3), 3);

  const RaceRules(this.title, this.penalty, this.cardsToLeave);

  final String title;

  /// What one drafting card costs.
  final Duration penalty;

  /// The card that puts a rider out of the race.
  final int cardsToLeave;
}

/// A blue card, for drafting.
class RaceCard {
  RaceCard(this.behind, this.at);

  /// Whose wheel it was.
  final String behind;

  /// Metres into the race.
  final double at;

  /// Whether its time has been sat out in a penalty box.
  bool served = false;
}

/// Being inside somebody's draft zone, or about to be.
class Draft {
  const Draft(
    this.rival, {
    required this.gap,
    required this.left,
    required this.passedYou,
    required this.clockStopped,
    this.carded = false,
  });

  final Rival rival;

  /// Metres to their front wheel.
  final double gap;

  /// Seconds left to get out of the zone, one way or the other.
  final double left;

  /// They came past you, so the way out is backwards.
  final bool passedYou;

  /// Through a sharp bend drafting is allowed.
  final bool clockStopped;

  /// A card was already given for this, and there is only one until the rider
  /// is out of the zone.
  final bool carded;
}

/// The riders lined up with somebody of this [ftp]: slower ones up the road to
/// be caught, faster ones behind to come past.
List<Rival> raceField({required int? ftp, double startAt = 0}) {
  const names = [
    'Lea', 'Tom', 'Ana', 'Ben', 'Mia', 'Luca', 'Eva', 'Jonas', //
    'Sara', 'Max', 'Nina', 'Paul', 'Ida', 'Leo', 'Zoe', 'Felix', //
    'Lena', 'Noah', 'Iris', 'David', 'Clara', 'Emil', 'Rosa',
  ];
  const looks = [
    'w-sprinter', 'm-rouleur', 'w-rouleur', 'm-classic', //
    'w-climber', 'm-sprinter', 'w-classic', 'm-climber',
  ];
  const inFront = 14;
  final power = (ftp ?? 180).toDouble();
  final behind = names.length - inFront;
  return [
    for (var i = 0; i < names.length; i++)
      Rival(
        names[i],
        looks[i % looks.length],
        const [0.15, -0.1, 0.2, 0.0, -0.2][i % 5],
        i < inFront
            // The farther up the road, the less slow.
            ? power * (0.60 + 0.16 * i / inFront)
            : power * (0.79 + 0.15 * (i - inFront) / behind),
        i < inFront
            ? startAt + 35 + i * 40.0 + i * i * 2.5
            : startAt - 25 - (i - inFront) * 45.0,
      ),
  ];
}

class Race extends RouteRide {
  Race(
    super.track,
    this.rules, {
    required super.rivals,
    super.startAt,
    super.massKg,
    List<double>? boxes,
  }) : boxes = boxes ?? boxesFor(track);

  /// Metres from a front wheel within which the rider behind is drafting.
  static const zone = 12.0;

  /// Seconds a rider may spend in somebody's zone.
  static const passTime = 25.0;

  /// A penalty box every five kilometres, and one shortly before the line.
  static List<double> boxesFor(RouteTrack track) => [
    for (var at = 5000.0; at < track.length - 800; at += 5000) at,
    max(track.length / 2, track.length - 300),
  ];

  final RaceRules rules;

  /// Metres into the route at which there is a penalty box.
  final List<double> boxes;

  final cards = <RaceCard>[];

  /// The zone the rider is in now, if any.
  Draft? draft;

  /// Who came past most recently, and how many times anybody has.
  Rival? passedBy;
  int timesPassed = 0;

  /// Seconds still to sit in the penalty box; null when not in one.
  double? serving;

  /// How many riders have gone by during this stop.
  int gonePast = 0;

  bool get out => cards.length >= rules.cardsToLeave;

  /// Time owed for cards that have not been sat out.
  Duration get owed => rules.penalty * cards.where((c) => !c.served).length;

  /// Where the time owed is to be sat out; null when nothing is owed, or no
  /// box is left and it goes onto the time at the end.
  double? get nextBox {
    if (out || owed == Duration.zero) return null;
    for (final box in boxes) {
      if (box > distance) return box;
    }
    return null;
  }

  /// Seconds each rider has used up in each other rider's zone.
  final _used = <Rival, double>{};

  /// Those who came past and are not yet a zone's length up the road.
  final _cameBy = <Rival>{};

  /// Those a card was given for, until the rider is out of their zone.
  final _cardedFor = <Rival>{};

  /// Who counts as up the road. Two riders who are about level keep their
  /// order until one is clearly past, as neither position is known that well.
  final _ahead = <Rival, bool>{};

  static const _clearly = 1.5;

  /// Race seconds at which each rider crossed the line.
  final _finishedAt = <Rival, double>{};

  bool _started = false;

  /// The race clock, with any time that could not be sat out added.
  double get raceTime => time + (finished && !out ? owed.inSeconds : 0);

  /// The race clock without any of the penalties.
  double get ridingTime =>
      raceTime - (out ? 0 : rules.penalty.inSeconds * cards.length);

  int get riders => rivals.length + 1;

  /// Where the rider lies now, or where they finished.
  int get place => finished
      ? placeWith(raceTime)
      : 1 +
            rivals
                .where(
                  (r) => _finishedAt.containsKey(r) || r.distance > distance,
                )
                .length;

  /// The place a finish after [seconds] of race time is worth.
  int placeWith(double seconds) {
    var ahead = 0;
    for (final rival in rivals) {
      final at = _finishedAt[rival] ?? _finishOf(rival, before: seconds);
      if (at != null && at < seconds) ahead++;
    }
    return ahead + 1;
  }

  /// When [rival] will cross the line, or null if not [before] then.
  double? _finishOf(Rival rival, {required double before}) {
    var at = rival.distance;
    for (var t = time; t < before; t++) {
      at += speedFor(rival.watts, track.grade(at), massKg);
      if (at >= track.length) return t + 1;
    }
    return null;
  }

  /// Moves the race on by [seconds], in which the rider covered [meters]. The
  /// others ride on whether the rider does or not.
  @override
  String? advance(double meters, double seconds) {
    if (finished || (meters <= 0 && seconds <= 0)) return null;
    // The gun goes with the first turn of the wheel.
    if (!_started && meters <= 0) return null;
    _started = true;
    time += seconds;

    for (final rival in rivals) {
      _ahead[rival] ??= rival.distance > distance;
    }
    final wereAhead = Map.of(_ahead);
    for (final rival in rivals) {
      if (_finishedAt.containsKey(rival)) continue;
      rival.distance += speedOf(rival) * seconds;
      if (rival.distance >= track.length) {
        rival.distance = track.length;
        _finishedAt[rival] = time;
      }
    }

    if (serving case final left?) {
      for (final rival in rivals) {
        _ahead[rival] = rival.distance > distance;
        if (!wereAhead[rival]! && _ahead[rival]!) gonePast++;
      }
      if (left > seconds) {
        serving = left - seconds;
      } else {
        serving = null;
        for (final card in cards) {
          card.served = true;
        }
        // Whoever is just ahead now came past a standing rider.
        _used.clear();
        _cameBy
          ..clear()
          ..addAll(rivals.where((r) => _inZone(r)));
      }
      return null;
    }

    final box = nextBox;
    distance = min(distance + max(0, meters), track.length);
    if (box != null && distance >= box) {
      distance = box;
      serving = owed.inSeconds.toDouble();
      gonePast = 0;
      draft = null;
      for (final rival in rivals) {
        _ahead[rival] = rival.distance > distance;
      }
      return null;
    }

    String? news;
    for (final rival in rivals) {
      final gap = rival.distance - distance;
      final ahead =
          _finishedAt.containsKey(rival) ||
          (gap.abs() > _clearly ? gap > 0 : wereAhead[rival]!);
      _ahead[rival] = ahead;
      rival.passed = !ahead;
      if (wereAhead[rival]! && !ahead) {
        _used.remove(rival);
        _cameBy.remove(rival);
        news = 'You passed ${rival.name}!';
      } else if (!wereAhead[rival]! && ahead) {
        _cameBy.add(rival);
        passedBy = rival;
        timesPassed++;
      }
    }
    _judge(seconds);
    if (finished) {
      draft = null;
      news = null;
    }
    return news;
  }

  bool _inZone(Rival rival) {
    final gap = rival.distance - distance;
    // Once inside, it takes a clear metre more to be out, so that riding
    // along the edge of a zone is not in and out all the time.
    final reach = rival == draft?.rival ? zone + 1 : zone;
    return !_finishedAt.containsKey(rival) &&
        (_ahead[rival] ?? true) &&
        gap > 0 &&
        gap <= reach;
  }

  bool get _sharpBend =>
      (track.heading(distance + 15) - track.heading(distance - 15)).abs() / 30 >
      0.025;

  void _judge(double seconds) {
    if (out || finished) {
      draft = null;
      return;
    }
    Rival? nearest;
    for (final rival in rivals) {
      if (!_inZone(rival)) continue;
      if (nearest == null || rival.distance < nearest.distance) nearest = rival;
    }
    // Time outside a zone is won back, at half the pace.
    _used.updateAll((r, used) => r == nearest ? used : used - seconds / 2);
    _used.removeWhere((r, used) => r != nearest && used <= 0);
    _cameBy.removeWhere((r) => r.distance - distance > zone);
    _cardedFor.removeWhere((r) => !_inZone(r));
    if (nearest == null) {
      draft = null;
      return;
    }
    final stopped = _sharpBend;
    final carded = _cardedFor.contains(nearest);
    var used = (_used[nearest] ?? 0) + (stopped || carded ? 0 : seconds);
    if (used >= passTime) {
      cards.add(RaceCard(nearest.name, distance));
      _cardedFor.add(nearest);
      used = 0;
      if (out) {
        draft = null;
        return;
      }
    }
    _used[nearest] = used;
    draft = Draft(
      nearest,
      gap: nearest.distance - distance,
      left: passTime - used,
      passedYou: _cameBy.contains(nearest),
      clockStopped: stopped,
      carded: _cardedFor.contains(nearest),
    );
  }
}
