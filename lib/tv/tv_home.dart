/// What the TV shows while nobody is riding: the road going by, and what to do
/// next to be on it.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../routes/route_track.dart';
import '../ui/ride_art.dart';
import '../ui/route_view.dart';
import 'tv_message.dart';

const _green = Color(0xff4fe08f);
const _quiet = Color(0xffdcd9f2);
const _panel = Color(0xd90d0f22);

// TVs can cut off the outer 5 %, so nothing to read goes there.
const _side = 64.0;
const _width = 430.0;

const _stepsTop = 326.0;
const _stepHeight = 94.0;
const _stepsPad = 16.0;

const _cardsTop = 252.0;
const _cardHeight = 124.0;
const _cardGap = 16.0;

/// Laid out as if for a 720p screen, and scaled to the one there is.
class TvHome extends StatefulWidget {
  const TvHome({
    super.key,
    required this.home,
    required this.phone,
    required this.art,
  });

  final TvHomeNow home;

  /// Whether a phone is connected.
  final bool phone;
  final RideArt art;

  @override
  State<TvHome> createState() => _TvHomeState();
}

class _TvHomeState extends State<TvHome> with SingleTickerProviderStateMixin {
  /// A gently rolling road that repeats itself every [_lap] metres, so it can
  /// go on for ever.
  static const _lap = 2400.0;
  static final _road = () {
    const spacing = 5.0;
    double wave(int i, double times) =>
        sin(2 * pi * times * i * spacing / _lap);
    final count = (_lap + 600) ~/ spacing;
    return RouteTrack(
      spacing: spacing,
      elevations: [
        for (var i = 0; i <= count; i++) 9 * wave(i, 2) + 4 * wave(i, 5),
      ],
      headings: [
        for (var i = 0; i <= count; i++) 0.55 * wave(i, 3) + 0.25 * wave(i, 7),
      ],
    );
  }();

  late final Ticker _ticker;
  Timer? _nextPicture;
  Duration _at = Duration.zero;
  final _motion = RideMotion();
  double _ridden = 0;
  double _pedals = 0;
  double _clock = 0;

  /// The words and panels, drawn once and kept as a picture over the road.
  final _kept = SnapshotController(allowSnapshotting: true);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(TvHome old) {
    super.didUpdateWidget(old);
    _kept.clear();
  }

  @override
  void dispose() {
    _nextPicture?.cancel();
    _ticker.dispose();
    _motion.dispose();
    _kept.dispose();
    super.dispose();
  }

  bool get _ready => widget.phone && widget.home.trainer == TvTrainer.connected;

  void _tick(Duration elapsed) {
    // The same even pace as a ride.
    _ticker.muted = true;
    _nextPicture = Timer(
      const Duration(milliseconds: 24),
      () => _ticker.muted = false,
    );
    final dt = min((elapsed - _at).inMicroseconds / 1e6, 0.2);
    _at = elapsed;
    // Unhurried until the trainer is there, then eager.
    final speed = _ready ? 7.5 : 4.5;
    _ridden = (_ridden + speed * dt) % _lap;
    _pedals += (_ready ? 1.35 : 1.0) * dt;
    _clock += dt;
    _motion.move(
      distance: _ridden + 100,
      pedals: _pedals,
      clock: _clock,
      speed: speed * 3.6,
    );
  }

  @override
  Widget build(BuildContext context) {
    final trainer = widget.phone ? widget.home.trainer : null;
    final (headline, below) = switch (trainer) {
      null => ('Up for a ride?', 'Three steps and you are on the road.'),
      TvTrainer.asleep => (
        'Get on your bike.',
        'Your trainer is still asleep.',
      ),
      TvTrainer.found => ('There it is.', 'Your trainer is awake and waiting.'),
      TvTrainer.connected => ('Where to today?', 'Pick a ride on your phone.'),
    };
    final done = switch (trainer) {
      null => 0,
      TvTrainer.asleep => 1,
      TvTrainer.found => 2,
      TvTrainer.connected => 3,
    };
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: 1280,
        height: 720,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RouteViewPainter(
                    track: _road,
                    motion: _motion,
                    art: widget.art,
                    rider: widget.home.rider,
                    jersey: Color(widget.home.jersey),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: SnapshotWidget(
                controller: _kept,
                autoresize: true,
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xb0060714), Color(0x00060714)],
                            stops: [0, 0.55],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: _side,
                      top: 44,
                      width: 540,
                      child: _Heading(headline, below),
                    ),
                    if (done < 3)
                      Positioned(
                        left: _side,
                        top: _stepsTop,
                        width: _width,
                        child: _Steps(done),
                      )
                    else
                      for (final (i, way) in _Way.values.indexed)
                        Positioned(
                          left: _side,
                          top: _cardsTop + i * (_cardHeight + _cardGap),
                          width: _width,
                          height: _cardHeight,
                          child: _Card(way),
                        ),
                  ],
                ),
              ),
            ),
            // What moves on top of the panels is left out of the kept picture.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _Moving(_motion, done)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.headline, this.below);

  final String headline;
  final String below;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Mein Trainer',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: _green,
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 92,
        width: 540,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            headline,
            style: const TextStyle(
              fontSize: 74,
              height: 1.05,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(below, style: const TextStyle(fontSize: 30, color: _quiet)),
    ],
  );
}

class _Steps extends StatelessWidget {
  const _Steps(this.done);

  final int done;

  @override
  Widget build(BuildContext context) {
    final words = [
      done > 0
          ? 'Phone connected'
          : 'Open Mein Trainer on your phone and tap Show on TV',
      done > 1 ? 'Trainer is awake' : 'Pedal a few turns to wake your trainer',
      'Tap Connect on your phone',
    ];
    return Container(
      padding: const EdgeInsets.all(_stepsPad),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(34),
      ),
      child: Column(
        children: [
          for (final (i, text) in words.indexed)
            SizedBox(
              height: _stepHeight,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  Container(
                    width: 50,
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < done ? _green : null,
                      border: Border.all(
                        width: 3,
                        color: i <= done ? _green : const Color(0xff3a3d58),
                      ),
                    ),
                    child: i < done
                        ? const Icon(
                            Icons.check,
                            size: 32,
                            color: Color(0xff06210f),
                          )
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: i == done
                                  ? _green
                                  : const Color(0xff8c89a8),
                            ),
                          ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 25,
                        height: 1.15,
                        fontWeight: i == done
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: i == done
                            ? Colors.white
                            : i < done
                            ? _quiet
                            : const Color(0xff8c89a8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The three ways to ride, and where each is found on the phone.
enum _Way {
  free('Free ride', 'Ride tab', [Color(0xf01b1745), Color(0xf06b3f6e)]),
  workout('Workout', 'Workouts tab', [Color(0xf03a1d3f), Color(0xf08a3b3b)]),
  route('Route', 'Routes tab', [Color(0xf00f3a3b), Color(0xf02b6b55)]);

  const _Way(this.title, this.where, this.colors);

  final String title;
  final String where;
  final List<Color> colors;
}

class _Card extends StatelessWidget {
  const _Card(this.way);

  final _Way way;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 26),
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: way.colors),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          way.title,
          style: const TextStyle(
            fontSize: 38,
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(way.where, style: const TextStyle(fontSize: 23, color: _quiet)),
      ],
    ),
  );
}

/// The ring around the step that is next, or the little pictures on the cards.
class _Moving extends CustomPainter {
  _Moving(this.motion, this.done) : super(repaint: motion);

  final RideMotion motion;
  final int done;

  @override
  void paint(Canvas canvas, Size size) {
    final t = motion.clock;
    if (done < 3) {
      final grown = (t / 1.6) % 1;
      canvas.drawCircle(
        Offset(
          _side + _stepsPad + 31,
          _stepsTop + _stepsPad + (done + 0.5) * _stepHeight,
        ),
        27 + grown * 17,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - grown)
          ..color = _green.withValues(alpha: 0.7 * (1 - grown)),
      );
      return;
    }
    Rect art(int card) => Rect.fromLTWH(
      _side + 280,
      _cardsTop + card * (_cardHeight + _cardGap) + 24,
      122,
      _cardHeight - 48,
    );
    final paint = Paint();

    // A sun over a road.
    var box = art(0);
    final rise = 6 * sin(t * 1.1);
    canvas
      ..save()
      ..clipRect(box)
      ..drawCircle(
        Offset(box.center.dx, box.top + 38 - rise),
        30,
        paint..color = const Color(0xffffc37a),
      )
      ..drawRect(
        Rect.fromLTRB(box.left, box.top + 40, box.right, box.bottom),
        paint..color = const Color(0xff101a24),
      )
      ..drawPath(
        Path()
          ..moveTo(box.center.dx - 6, box.top + 40)
          ..lineTo(box.center.dx + 6, box.top + 40)
          ..lineTo(box.center.dx + 52, box.bottom)
          ..lineTo(box.center.dx - 52, box.bottom)
          ..close(),
        paint..color = const Color(0xff39435a),
      )
      ..restore();

    // Bars working.
    box = art(1);
    const heights = [0.55, 0.95, 0.45, 1.0, 0.38];
    const colors = [
      Color(0xff62b58a),
      Color(0xfff0a04b),
      Color(0xff8ba3ad),
      Color(0xffe05a5a),
      Color(0xff8ba3ad),
    ];
    for (var i = 0; i < heights.length; i++) {
      final high = box.height * heights[i] * (0.8 + 0.2 * sin(t * 2 + i * 1.3));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(box.left + i * 25, box.bottom - high, 21, high),
          const Radius.circular(5),
        ),
        paint..color = colors[i],
      );
    }

    // A dot climbing a hill.
    box = art(2);
    Offset on(double u) => Offset(
      box.left + u * box.width,
      box.bottom - 8 - (box.height - 18) * (u * u * (3 - 2 * u)),
    );
    final hill = Path()..moveTo(on(0).dx, on(0).dy);
    for (var i = 1; i <= 20; i++) {
      hill.lineTo(on(i / 20).dx, on(i / 20).dy);
    }
    canvas
      ..drawPath(
        hill,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = _green,
      )
      ..drawCircle(on((t / 4) % 1), 10, paint..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Moving old) => old.done != done || old.motion != motion;
}
