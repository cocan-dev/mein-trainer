/// A cheer from the coach: a dark card on the empty road under the rider, where
/// nothing else is drawn, so that it reads the same on every route.
library;

import 'package:material_ui/material_ui.dart';

import 'coach.dart';
import 'peeking_goat.dart';

const _card = Color(0xff10122a);
const _mint = Color(0xff6ee7b0);

/// The cheer as a card, in one of three looks: with the goat, plain, or with a
/// big word over the line.
class CheerCard extends StatelessWidget {
  const CheerCard({super.key, required this.cheer, required this.scale});

  final Cheer cheer;

  /// How big the card is drawn, like the figures around it.
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final line = Text(
      cheer.text,
      style: TextStyle(
        fontSize: 17 * s,
        height: 1.15,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    );
    final Widget inside = switch (cheer.style) {
      CheerStyle.goat => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10 * s,
        children: [
          GoatFace(width: 50 * s, glasses: 1),
          Flexible(child: line),
        ],
      ),
      CheerStyle.line => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10 * s,
        children: [
          Container(
            width: 11 * s,
            height: 11 * s,
            decoration: const BoxDecoration(
              color: _mint,
              shape: BoxShape.circle,
            ),
          ),
          Flexible(child: line),
        ],
      ),
      CheerStyle.shout => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 2 * s,
        children: [
          Text(
            cheer.shout,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 38 * s,
              height: 1.05,
              fontWeight: FontWeight.w800,
              color: _mint,
              letterSpacing: -0.5 * s,
            ),
          ),
          Text(
            cheer.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16 * s,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    };
    return Container(
      constraints: BoxConstraints(maxWidth: 330 * s),
      padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 8 * s),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16 * s),
        border: Border.all(color: _mint, width: 1.5 * s),
      ),
      child: inside,
    );
  }
}

/// The cheer where it is shown, or nothing when there is none. It fades in and
/// out, and does not take touches.
class CheerSpot extends StatelessWidget {
  const CheerSpot({super.key, required this.cheer, required this.scale});

  final Cheer? cheer;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final cheer = this.cheer;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: cheer == null
            ? const SizedBox.shrink()
            : Semantics(
                key: ValueKey(cheer),
                liveRegion: true,
                label: cheer.text,
                child: ExcludeSemantics(
                  child: CheerCard(cheer: cheer, scale: scale),
                ),
              ),
      ),
    );
  }
}

/// The cheer on a TV, on the left over the route, right above the slope and
/// the profile.
class CheerView extends StatelessWidget {
  const CheerView({super.key, required this.cheer});

  final Cheer? cheer;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 64, bottom: 262),
      child: CheerSpot(cheer: cheer, scale: 1.55),
    ),
  );
}
