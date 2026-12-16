/// What a race is saying to the rider at this moment. It is worked out once,
/// on the phone, and the phone and the TV both show it, so the two cannot tell
/// different stories.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../ui/format.dart';
import 'race.dart';

/// How worried the rider should be.
enum RaceTone { clear, warning, late }

enum NoticeKind { box, passed, card, out }

/// Something big enough to take the middle of the screen for a while.
class RaceNotice {
  const RaceNotice(
    this.kind, {
    required this.title,
    this.big = '',
    this.lines = const [],
    this.alarm,
  });

  factory RaceNotice.fromJson(Map<String, dynamic> json) => RaceNotice(
    NoticeKind.values.byName(json['kind'] as String),
    title: json['title'] as String,
    big: json['big'] as String,
    lines: (json['lines'] as List).cast<String>().toList(),
    alarm: json['alarm'] as String?,
  );

  final NoticeKind kind;

  /// A figure to show large: the countdown, or what is written on the card.
  final String big;
  final String title;
  final List<String> lines;
  final String? alarm;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'title': title,
    'big': big,
    'lines': lines,
    'alarm': alarm,
  };
}

/// How the race went, once the line is crossed.
class RaceResult {
  const RaceResult({
    required this.headline,
    required this.rows,
    this.place,
    this.of,
    this.total,
    this.remark,
  });

  factory RaceResult.of(Race race) {
    final place = race.place;
    final cards = race.cards;
    final clean = race.placeWith(race.ridingTime);
    return RaceResult(
      headline: race.out ? 'You finished, out of the race' : 'Race finished',
      place: race.out ? null : ordinal(place),
      of: race.out ? null : 'of ${race.riders} riders',
      rows: [
        ('Riding time', _clock(race.ridingTime)),
        for (final card in cards)
          (
            'Drafting, km ${(card.at / 1000).toStringAsFixed(1)}',
            race.out
                ? 'blue card'
                : '+ ${_clock(race.rules.penalty.inSeconds)}',
          ),
      ],
      total: race.out ? null : _clock(race.raceTime),
      remark: race.out
          ? null
          : cards.isEmpty
          ? 'A clean race, no cards.'
          : clean < place
          ? 'Without ${cards.length == 1 ? 'the card' : 'the cards'} '
                'you would have been ${ordinal(clean)}.'
          : null,
    );
  }

  factory RaceResult.fromJson(Map<String, dynamic> json) => RaceResult(
    headline: json['headline'] as String,
    place: json['place'] as String?,
    of: json['of'] as String?,
    rows: [
      for (final row in json['rows'] as List)
        (row[0] as String, row[1] as String),
    ],
    total: json['total'] as String?,
    remark: json['remark'] as String?,
  );

  final String headline;
  final String? place;
  final String? of;

  /// The riding time first, then what each card cost.
  final List<(String, String)> rows;
  final String? total;
  final String? remark;

  Map<String, Object?> toJson() => {
    'headline': headline,
    'place': place,
    'of': of,
    'rows': [
      for (final (name, value) in rows) [name, value],
    ],
    'total': total,
    'remark': remark,
  };
}

/// Everything a race shows on top of the road.
class RaceFace {
  const RaceFace({
    required this.place,
    required this.riders,
    required this.toGo,
    this.owed,
    this.seconds,
    this.tone = RaceTone.clear,
    this.words,
    this.notice,
    this.result,
  });

  factory RaceFace.of(Race race, [NoticeKind? moment]) {
    final draft = race.draft;
    final owed = race.owed;
    final box = race.nextBox;
    final notice = _notice(race, moment);
    return RaceFace(
      place: ordinal(race.place),
      riders: race.riders,
      toGo:
          '${((race.track.length - race.distance) / 1000).toStringAsFixed(1)} '
          'km to go',
      owed: owed > Duration.zero && !race.out && race.serving == null
          ? box == null
                ? '+${_clock(owed.inSeconds)} at the finish'
                : '${_clock(owed.inSeconds)} at the box in '
                      '${_far(box - race.distance)}'
          : null,
      seconds: draft != null && !draft.carded && notice == null
          ? draft.left.ceil()
          : null,
      tone: toneOf(draft),
      words: _words(race),
      notice: notice,
      result: race.finished ? RaceResult.of(race) : null,
    );
  }

  factory RaceFace.fromJson(Map<String, dynamic> json) => RaceFace(
    place: json['place'] as String,
    riders: json['riders'] as int,
    toGo: json['toGo'] as String,
    owed: json['owed'] as String?,
    seconds: json['seconds'] as int?,
    tone: RaceTone.values.byName(json['tone'] as String),
    words: json['words'] as String?,
    notice: switch (json['notice']) {
      final Map<String, dynamic> notice => RaceNotice.fromJson(notice),
      _ => null,
    },
    result: switch (json['result']) {
      final Map<String, dynamic> result => RaceResult.fromJson(result),
      _ => null,
    },
  );

  final String place;
  final int riders;
  final String toGo;

  /// The time still to be sat out, and where.
  final String? owed;

  /// Seconds left to get out of somebody's zone, while that clock is shown.
  final int? seconds;
  final RaceTone tone;

  /// One line on what is going on, or what to do.
  final String? words;
  final RaceNotice? notice;
  final RaceResult? result;

  Map<String, Object?> toJson() => {
    'place': place,
    'riders': riders,
    'toGo': toGo,
    'owed': owed,
    'seconds': seconds,
    'tone': tone.name,
    'words': words,
    'notice': notice?.toJson(),
    'result': result?.toJson(),
  };

  static RaceTone toneOf(Draft? draft) => draft == null || draft.clockStopped
      ? RaceTone.clear
      : draft.left > 10
      ? RaceTone.warning
      : RaceTone.late;

  static String? _words(Race race) {
    if (race.out) return 'Out of the race';
    final draft = race.draft;
    if (draft != null) {
      final name = draft.rival.name;
      return draft.carded
          ? 'Pass $name or drop back'
          : draft.clockStopped
          ? 'Sharp bend · clock stopped'
          : draft.passedYou
          ? '$name passed you · drop back ${max(1, (Race.zone - draft.gap).ceil())} m'
          : draft.left > 10
          ? 'Drafting · pass $name'
          : 'Pass now or get a card';
    }
    final next = race.next;
    if (next == null || race.finished) return null;
    final gap = next.distance - race.distance;
    return gap > Race.zone && gap < 60
        ? '${next.name}’s zone in ${(gap - Race.zone).ceil()} m'
        : null;
  }

  static RaceNotice? _notice(Race race, NoticeKind? moment) {
    if (race.serving case final left?) {
      return RaceNotice(
        NoticeKind.box,
        big: _clock(left),
        title: 'Keep your legs turning',
        lines: const [
          'Pedal as softly as you like, so the trainer stays on. '
              'You won’t move until the clock is done.',
        ],
        alarm: switch (race.gonePast) {
          0 => null,
          1 => '1 rider has gone past',
          final n => '$n riders have gone past',
        },
      );
    }
    switch (moment) {
      case null || NoticeKind.box:
        return null;
      case NoticeKind.passed:
        final draft = race.draft;
        if (draft == null || !draft.passedYou) return null;
        return RaceNotice(
          NoticeKind.passed,
          title: '${draft.rival.name} passed you',
          lines: const ['Ease off and drop out of the zone.'],
        );
      case NoticeKind.card:
        final box = race.nextBox;
        final left = race.rules.cardsToLeave - race.cards.length;
        return RaceNotice(
          NoticeKind.card,
          big: _clock(race.rules.penalty.inSeconds),
          title: 'Blue card: drafting',
          lines: [
            'You stayed behind ${race.cards.last.behind} for more than '
                '${Race.passTime.round()} seconds.',
            box == null
                ? 'There is no penalty box left, so it goes on your time.'
                : 'Serve it at the penalty box, in ${_far(box - race.distance)}.',
            left == 1
                ? 'One more and you are out of the race.'
                : '$left more and you are out of the race.',
          ],
        );
      case NoticeKind.out:
        return RaceNotice(
          NoticeKind.out,
          big: '${race.cards.length}',
          title: 'You’re out of the race',
          lines: [
            '${race.cards.length} cards for drafting. '
                'You can still ride to the finish.',
          ],
        );
    }
  }
}

/// 1st, 2nd, 3rd, 4th and so on.
String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

String _clock(num seconds) => formatDuration(Duration(seconds: seconds.ceil()));

String _far(double metres) => metres < 950
    ? '${(metres / 10).ceil() * 10} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

/// Watches a race and says what it has to say. Some things deserve the middle
/// of the screen for a moment, and this keeps track of which and how long.
class RaceTeller extends ChangeNotifier {
  RaceTeller(this.race, this._changed)
    : _cards = race.cards.length,
      _passes = race.timesPassed {
    _changed.addListener(_look);
  }

  final Race race;

  /// Ticks when the race may look different.
  final Listenable _changed;

  int _cards;
  int _passes;
  NoticeKind? _moment;
  Timer? _timer;

  RaceFace get face => RaceFace.of(race, _moment);

  void _look() {
    if (race.cards.length > _cards) {
      _cards = race.cards.length;
      race.out
          ? _show(NoticeKind.out, null)
          : _show(NoticeKind.card, const Duration(seconds: 5));
    }
    if (race.timesPassed > _passes) {
      _passes = race.timesPassed;
      // Only worth saying when it leaves the rider in somebody's zone, and
      // never over a card.
      if ((race.draft?.passedYou ?? false) &&
          (_moment == null || _moment == NoticeKind.passed)) {
        _show(NoticeKind.passed, const Duration(milliseconds: 2500));
      }
    }
    notifyListeners();
  }

  void _show(NoticeKind moment, Duration? howLong) {
    _timer?.cancel();
    _moment = moment;
    if (howLong != null) _timer = Timer(howLong, dismiss);
  }

  void dismiss() {
    _timer?.cancel();
    _moment = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _changed.removeListener(_look);
    _timer?.cancel();
    super.dispose();
  }
}
