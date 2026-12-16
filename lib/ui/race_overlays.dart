/// What a race puts over the road: the drafting clock, cards, the penalty box
/// and, at the end, how it went.
library;

import 'package:material_ui/material_ui.dart';

import '../routes/race.dart';
import '../routes/race_face.dart';
import 'ride_hud.dart';

const _quiet = Color(0xffc9c6e8);
const _blue = Color(0xff2f63e6);
const _figures = [FontFeature.tabularFigures()];

const draftClear = Color(0xff86e3cf);
const draftWarning = Color(0xfff5b83d);
const draftLate = Color(0xffff5d5d);

Color toneColor(RaceTone tone) => switch (tone) {
  RaceTone.clear => draftClear,
  RaceTone.warning => draftWarning,
  RaceTone.late => draftLate,
};

/// The color of a draft zone as things stand.
Color draftColor(Draft? draft) => toneColor(RaceFace.toneOf(draft));

/// What a race puts over the road while it is on: the drafting clock with its
/// words, or whatever has the middle of the screen. Fills the screen, under the
/// buttons.
class RaceOverlay extends StatelessWidget {
  const RaceOverlay({super.key, required this.teller});

  final RaceTeller teller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: teller,
    builder: (context, _) {
      final face = teller.face;
      final notice = face.notice;
      return LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final wide = size.width > size.height;
          final s = hudScale(size);
          if (notice == null) {
            return Stack(
              children: [
                Positioned(
                  left: wide ? size.width * 0.4 : 12,
                  right: wide ? 64 * s : 12,
                  // In the sky, where it covers nobody.
                  top: wide ? 14 * s : size.height * 0.245,
                  child: _words(face, s),
                ),
              ],
            );
          }
          return GestureDetector(
            onTap: notice.kind == NoticeKind.box ? null : teller.dismiss,
            child: ColoredBox(
              color: const Color(0xd9100d24),
              child: Center(
                child: Padding(
                  // Between the figures, which stay where they are.
                  padding: wide
                      ? EdgeInsets.fromLTRB(
                          size.width * 0.31,
                          12,
                          size.width * 0.41,
                          12,
                        )
                      : EdgeInsets.fromLTRB(
                          16,
                          size.height * 0.27,
                          16,
                          size.height * 0.34,
                        ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(width: 300, child: _whole(notice)),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _words(RaceFace face, double s) {
    final words = face.words;
    if (words == null) return const SizedBox.shrink();
    final color = toneColor(face.tone);
    return IgnorePointer(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10 * s,
            children: [
              if (face.seconds case final seconds?)
                _Ring(seconds: seconds, color: color, scale: s),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 16 * s,
                  vertical: 10 * s,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xcc11132a),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(width: 2, color: color),
                ),
                child: Text(
                  words,
                  style: hudStyle(16 * s, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _whole(RaceNotice notice) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ...switch (notice.kind) {
        NoticeKind.box => [
          const Text('Penalty box', style: TextStyle(color: _quiet)),
          Text(
            notice.big,
            style: const TextStyle(
              fontSize: 84,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFeatures: _figures,
            ),
          ),
        ],
        NoticeKind.passed => const [
          Icon(Icons.south, size: 76, color: draftWarning),
        ],
        NoticeKind.card || NoticeKind.out => [_card(notice.big)],
      },
      _title(notice.title),
      for (final line in notice.lines) _text(line),
      if (notice.alarm case final alarm?)
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Text(
            alarm,
            style: const TextStyle(fontSize: 16, color: Color(0xffff9a9a)),
          ),
        ),
      if (notice.kind == NoticeKind.out)
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: FilledButton(
            onPressed: teller.dismiss,
            child: const Text('Keep riding'),
          ),
        ),
    ],
  );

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
  const _Ring({
    required this.seconds,
    required this.color,
    required this.scale,
  });

  final int seconds;
  final Color color;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$seconds seconds to pass',
      excludeSemantics: true,
      child: Container(
        width: 68 * scale,
        height: 68 * scale,
        decoration: const BoxDecoration(
          color: Color(0xcc11132a),
          shape: BoxShape.circle,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.square(
              dimension: 60 * scale,
              child: CircularProgressIndicator(
                value: seconds / Race.passTime,
                strokeWidth: 6.5 * scale,
                strokeCap: StrokeCap.round,
                color: color,
              ),
            ),
            Text('$seconds', style: hudStyle(28 * scale)),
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
    final result = RaceResult.of(race);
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
                          result.headline,
                          textAlign: TextAlign.center,
                          style: quiet,
                        ),
                        if (result.place case final place?) ...[
                          Text(
                            place,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontSize: 96,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            result.of!,
                            textAlign: TextAlign.center,
                            style: quiet,
                          ),
                        ],
                        const SizedBox(height: 18),
                        for (final (i, (name, value)) in result.rows.indexed)
                          row(
                            name,
                            value,
                            color: i == 0 ? null : const Color(0xff7fa4ff),
                          ),
                        if (result.total case final total?)
                          row('Race time', total, strong: true),
                        if (result.remark case final remark?)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text(
                              remark,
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
