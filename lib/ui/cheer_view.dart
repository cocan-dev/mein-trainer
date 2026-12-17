/// A cheer from the coach, drawn over the road in one of three ways.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'coach.dart';
import 'peeking_goat.dart';
import 'ride_hud.dart';

const _ink = Color(0xff241d3d);
const _cream = Color(0xfff6ecd9);
const _mint = Color(0xff6ee7b0);

/// The cheer, over the whole of a ride screen, or nothing when there is none.
/// It does not take touches, and it sits under the figures.
class CheerView extends StatelessWidget {
  const CheerView({super.key, required this.cheer, this.tv = false});

  final Cheer? cheer;

  /// On the TV the ride is laid out for one size and scaled as a whole.
  final bool tv;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final cheer = this.cheer;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: cheer == null
              ? const SizedBox.expand()
              : SizedBox.expand(
                  key: ValueKey(cheer),
                  child: Semantics(
                    liveRegion: true,
                    label: cheer.text,
                    child: ExcludeSemantics(child: _scene(cheer, size)),
                  ),
                ),
        );
      },
    ),
  );

  Widget _scene(Cheer cheer, Size size) {
    final s = tv ? 1.7 : hudScale(size);
    final wide = size.width > size.height;
    switch (cheer.style) {
      case CheerStyle.line:
        return Align(
          alignment: Alignment(0, tv ? -0.4 : (wide ? -0.62 : -0.38)),
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 14 * s),
            padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 9 * s),
            decoration: BoxDecoration(
              color: const Color(0xdd11132a),
              borderRadius: BorderRadius.circular(40 * s),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 9 * s,
              children: [
                Container(
                  width: 11 * s,
                  height: 11 * s,
                  decoration: const BoxDecoration(
                    color: _mint,
                    shape: BoxShape.circle,
                  ),
                ),
                Flexible(
                  child: Text(
                    cheer.text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16 * s,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case CheerStyle.shout:
        return Align(
          alignment: Alignment(0, tv ? -0.3 : (wide ? -0.5 : -0.3)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14 * s),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4 * s,
              children: [
                Text(
                  cheer.shout,
                  textAlign: TextAlign.center,
                  style: hudStyle(
                    52 * s,
                    color: _mint,
                  ).copyWith(letterSpacing: -0.5 * s),
                ),
                Text(
                  cheer.text,
                  textAlign: TextAlign.center,
                  style: hudStyle(16 * s, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        );
      case CheerStyle.goat:
        final width = tv ? 190.0 : 118 * s;
        final goat = Transform.rotate(
          angle: -14 * pi / 180,
          child: GoatFace(width: width),
        );
        final bubble = Container(
          constraints: BoxConstraints(maxWidth: tv ? 380.0 : 200 * s),
          padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 9 * s),
          decoration: BoxDecoration(
            color: _cream,
            borderRadius: BorderRadius.circular(17 * s),
          ),
          child: Text(
            cheer.text,
            style: TextStyle(
              fontSize: 15 * s,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
        );
        // He looks in from the right edge, with his words beside him.
        final top = size.height * (tv ? 0.42 : (wide ? 0.34 : 0.4));
        return Stack(
          children: [
            Positioned(right: -width * 0.22, top: top, child: goat),
            Positioned(
              right: width * 0.7,
              top: top + width * 0.05,
              child: bubble,
            ),
          ],
        );
    }
  }
}
