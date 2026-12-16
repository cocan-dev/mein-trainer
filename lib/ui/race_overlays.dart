/// What a race puts over the road: the drafting clock, cards, the penalty box
/// and, at the end, how it went.
library;

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../routes/race.dart';
import 'format.dart';

const _glass = Color(0xee11132a);
const _quiet = Color(0xffc9c6e8);
const _blue = Color(0xff2f63e6);
const _figures = [FontFeature.tabularFigures()];

const draftClear = Color(0xff86e3cf);
const draftWarning = Color(0xfff5b83d);
const draftLate = Color(0xffff5d5d);

/// The color of a draft zone as things stand.
Color draftColor(Draft? draft) => draft == null || draft.clockStopped
    ? draftClear
    : draft.left > 10
    ? draftWarning
    : draftLate;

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

/// Everything a race shows over the road while it is on. Goes on top of the
/// view and fills it.
class RaceOverlay extends StatefulWidget {
  const RaceOverlay({super.key, required this.race, required this.changed});

  final Race race;

  /// Ticks when the race may look different.
  final Listenable changed;

  @override
  State<RaceOverlay> createState() => _RaceOverlayState();
}

enum _Moment { card, passed, out }

class _RaceOverlayState extends State<RaceOverlay> {
  Race get race => widget.race;

  int _cards = 0;
  int _passes = 0;
  _Moment? _moment;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _cards = race.cards.length;
    _passes = race.timesPassed;
    widget.changed.addListener(_look);
  }

  @override
  void dispose() {
    widget.changed.removeListener(_look);
    _timer?.cancel();
    super.dispose();
  }

  /// Some things deserve the whole view for a moment.
  void _look() {
    if (race.cards.length > _cards) {
      _cards = race.cards.length;
      race.out
          ? _show(_Moment.out, null)
          : _show(_Moment.card, const Duration(seconds: 5));
    }
    if (race.timesPassed > _passes) {
      _passes = race.timesPassed;
      // Only worth saying when it leaves the rider in somebody's zone, and
      // never over a card.
      if ((race.draft?.passedYou ?? false) &&
          (_moment == null || _moment == _Moment.passed)) {
        _show(_Moment.passed, const Duration(milliseconds: 2500));
      }
    }
    setState(() {});
  }

  void _show(_Moment moment, Duration? howLong) {
    _timer?.cancel();
    _moment = moment;
    if (howLong != null) _timer = Timer(howLong, _dismiss);
  }

  void _dismiss() {
    _timer?.cancel();
    if (mounted) setState(() => _moment = null);
  }

  @override
  Widget build(BuildContext context) {
    final whole = _whole();
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(left: 8, top: 8, right: 124, child: _corner()),
        if (whole == null)
          Positioned(left: 8, right: 8, bottom: 10, child: _words())
        else
          Positioned.fill(
            child: GestureDetector(
              onTap: race.serving == null ? _dismiss : null,
              child: ColoredBox(
                color: const Color(0xd9100d24),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(width: 300, child: whole),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// How far is left, what is owed, and the clock while drafting.
  Widget _corner() {
    final draft = race.draft;
    final owed = race.owed;
    final box = race.nextBox;
    final left = (race.track.length - race.distance) / 1000;
    return Align(
      alignment: Alignment.topLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          _chip(
            Text(
              '${left.toStringAsFixed(1)} km to go',
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white,
                fontFeatures: _figures,
              ),
            ),
          ),
          if (owed > Duration.zero && !race.out && race.serving == null)
            _chip(
              Text(
                box == null
                    ? '+${_clock(owed.inSeconds)} at the finish'
                    : '${_clock(owed.inSeconds)} at the box in '
                          '${_far(box - race.distance)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  fontFeatures: _figures,
                ),
              ),
              color: _blue,
            ),
          if (draft != null && !draft.carded && _moment == null)
            _Ring(draft: draft, color: draftColor(draft)),
        ],
      ),
    );
  }

  static String _far(double metres) => metres < 950
      ? '${(metres / 10).ceil() * 10} m'
      : '${(metres / 1000).toStringAsFixed(1)} km';

  Widget _chip(Widget child, {Color color = _glass}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  /// One line at the bottom of the road: what is going on, or what to do.
  Widget _words() {
    final draft = race.draft;
    String? words;
    if (race.out) {
      words = 'Out of the race';
    } else if (draft != null) {
      final name = draft.rival.name;
      words = draft.carded
          ? 'Pass $name or drop back'
          : draft.clockStopped
          ? 'Sharp bend · clock stopped'
          : draft.passedYou
          ? '$name passed you · drop back ${max(1, (Race.zone - draft.gap).ceil())} m'
          : draft.left > 10
          ? 'Drafting · pass $name'
          : 'Pass now or get a card';
    } else {
      final next = race.next;
      if (next != null && !race.finished) {
        final gap = next.distance - race.distance;
        if (gap > Race.zone && gap < 60) {
          words = '${next.name}’s zone in ${(gap - Race.zone).ceil()} m';
        }
      }
    }
    if (words == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: _glass,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(width: 2, color: draftColor(draft)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              words,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                fontFeatures: _figures,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What takes over the view, if anything does.
  Widget? _whole() {
    if (race.serving case final left?) {
      return _message([
        const Text('Penalty box', style: TextStyle(color: _quiet)),
        Text(
          _clock(left),
          style: const TextStyle(
            fontSize: 84,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontFeatures: _figures,
          ),
        ),
        _title('Keep your legs turning'),
        _text(
          'Pedal as softly as you like, so the trainer stays on. '
          'You won’t move until the clock is done.',
        ),
        if (race.gonePast > 0)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              race.gonePast == 1
                  ? '1 rider has gone past'
                  : '${race.gonePast} riders have gone past',
              style: const TextStyle(fontSize: 16, color: Color(0xffff9a9a)),
            ),
          ),
      ]);
    }
    switch (_moment) {
      case null:
        return null;
      case _Moment.passed:
        final draft = race.draft;
        if (draft == null || !draft.passedYou) return null;
        return _message([
          const Icon(Icons.south, size: 76, color: draftWarning),
          _title('${draft.rival.name} passed you'),
          _text('Ease off and drop out of the zone.'),
        ]);
      case _Moment.card:
        final box = race.nextBox;
        final left = race.rules.cardsToLeave - race.cards.length;
        return _message([
          _card(_clock(race.rules.penalty.inSeconds)),
          _title('Blue card: drafting'),
          _text(
            'You stayed behind ${race.cards.last.behind} for more than '
            '${Race.passTime.round()} seconds.',
          ),
          _text(
            box == null
                ? 'There is no penalty box left, so it goes on your time.'
                : 'Serve it at the penalty box, in ${_far(box - race.distance)}.',
          ),
          _text(
            left == 1
                ? 'One more and you are out of the race.'
                : '$left more and you are out of the race.',
          ),
        ]);
      case _Moment.out:
        return _message([
          _card('${race.cards.length}'),
          _title('You’re out of the race'),
          _text(
            '${race.cards.length} cards for drafting. '
            'You can still ride to the finish.',
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: FilledButton(
              onPressed: _dismiss,
              child: const Text('Keep riding'),
            ),
          ),
        ]);
    }
  }

  Widget _message(List<Widget> children) =>
      Column(mainAxisSize: MainAxisSize.min, children: children);

  Widget _title(String words) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Text(
      words,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 28,
        height: 1.15,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
  );

  Widget _text(String words) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      words,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 16, color: _quiet),
    ),
  );

  Widget _card(String words) => Transform.rotate(
    angle: -0.12,
    child: Container(
      width: 112,
      height: 160,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _blue,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x882f63e6), blurRadius: 40)],
      ),
      child: Text(
        words,
        style: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFeatures: _figures,
        ),
      ),
    ),
  );
}

/// The seconds left, in a ring that empties.
class _Ring extends StatelessWidget {
  const _Ring({required this.draft, required this.color});

  final Draft draft;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final seconds = draft.left.ceil();
    return Semantics(
      label: '$seconds seconds to pass',
      excludeSemantics: true,
      child: Container(
        width: 84,
        height: 84,
        decoration: const BoxDecoration(color: _glass, shape: BoxShape.circle),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.square(
              dimension: 76,
              child: CircularProgressIndicator(
                value: draft.left / Race.passTime,
                strokeWidth: 8,
                strokeCap: StrokeCap.round,
                color: color,
              ),
            ),
            Text(
              '$seconds',
              style: const TextStyle(
                fontSize: 36,
                height: 1,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                fontFeatures: _figures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How the race went, over everything once the line is crossed.
class RaceResults extends StatelessWidget {
  const RaceResults({super.key, required this.race, required this.onDone});

  final Race race;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final place = race.place;
    final cards = race.cards;
    final clean = race.placeWith(race.ridingTime);
    final quiet = theme.textTheme.bodyLarge?.copyWith(
      color: colors.onSurfaceVariant,
    );
    Widget row(String name, String value, {Color? color, bool strong = false}) {
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: strong ? const Color(0xff16322f) : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            width: 1.5,
            color: strong ? colors.primary : colors.primaryContainer,
          ),
        ),
        child: Row(
          spacing: 12,
          children: [
            Expanded(child: Text(name, style: theme.textTheme.bodyLarge)),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: _figures,
              ),
            ),
          ],
        ),
      );
    }

    return ColoredBox(
      color: colors.surface,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          race.out
                              ? 'You finished, out of the race'
                              : 'Race finished',
                          textAlign: TextAlign.center,
                          style: quiet,
                        ),
                        if (!race.out) ...[
                          Text(
                            ordinal(place),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontSize: 96,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'of ${race.riders} riders',
                            textAlign: TextAlign.center,
                            style: quiet,
                          ),
                        ],
                        const SizedBox(height: 18),
                        row('Riding time', _clock(race.ridingTime)),
                        for (final card in cards)
                          row(
                            'Drafting, km ${(card.at / 1000).toStringAsFixed(1)}',
                            race.out
                                ? 'blue card'
                                : '+ ${_clock(race.rules.penalty.inSeconds)}',
                            color: const Color(0xff7fa4ff),
                          ),
                        if (!race.out)
                          row('Race time', _clock(race.raceTime), strong: true),
                        if (!race.out && (cards.isEmpty || clean < place))
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text(
                              cards.isEmpty
                                  ? 'A clean race, no cards.'
                                  : 'Without ${cards.length == 1 ? 'the card' : 'the cards'} '
                                        'you would have been ${ordinal(clean)}.',
                              textAlign: TextAlign.center,
                              style: quiet,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(60),
                    textStyle: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: onDone,
                  child: const Text('Done'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
