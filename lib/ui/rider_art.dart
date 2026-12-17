/// The riders seen from behind: drawn from shapes once, kept as pictures and
/// then only shown, so that their detail costs next to nothing while riding.
library;

import 'dart:math';
import 'dart:ui';

enum Hair { short, ponytail, braid, curls, bob }

enum Helmet { road, aero, cap }

/// One of the riders to choose from.
class RiderLook {
  const RiderLook({
    required this.id,
    required this.name,
    required this.woman,
    required this.skin,
    required this.hair,
    required this.hairColor,
    required this.jersey,
    required this.helmet,
    required this.helmetColor,
    required this.shoulder,
    required this.waist,
    required this.hip,
    required this.thigh,
    this.steel = false,
  });

  final String id;

  /// What kind of rider, such as `Climber`.
  final String name;
  final bool woman;
  final int skin;
  final Hair hair;
  final int hairColor;

  /// Worn unless another color is picked.
  final int jersey;
  final Helmet helmet;
  final int helmetColor;

  /// Half widths of the body, and the girth of the thigh.
  final double shoulder;
  final double waist;
  final double hip;
  final double thigh;

  /// An old steel bike with a leather saddle.
  final bool steel;
}

const riderLooks = [
  RiderLook(
    id: 'w-climber',
    name: 'Climber',
    woman: true,
    skin: 0xffd9a07a,
    hair: Hair.ponytail,
    hairColor: 0xffa5481c,
    jersey: 0xff1d9e75,
    helmet: Helmet.road,
    helmetColor: 0xfff4f4f8,
    shoulder: 21,
    waist: 10.5,
    hip: 21,
    thigh: 10.5,
  ),
  RiderLook(
    id: 'w-sprinter',
    name: 'Sprinter',
    woman: true,
    skin: 0xffe3b08c,
    hair: Hair.braid,
    hairColor: 0xffe2bc62,
    jersey: 0xffd8362f,
    helmet: Helmet.aero,
    helmetColor: 0xff20222e,
    shoulder: 26,
    waist: 14,
    hip: 25,
    thigh: 14,
  ),
  RiderLook(
    id: 'w-rouleur',
    name: 'Rouleur',
    woman: true,
    skin: 0xff8a5436,
    hair: Hair.curls,
    hairColor: 0xff231410,
    jersey: 0xffd8508f,
    helmet: Helmet.road,
    helmetColor: 0xffffb02e,
    shoulder: 24,
    waist: 12,
    hip: 23,
    thigh: 12,
  ),
  RiderLook(
    id: 'w-classic',
    name: 'Classic',
    woman: true,
    skin: 0xffc98f6b,
    hair: Hair.bob,
    hairColor: 0xff1c1512,
    jersey: 0xffe8dcc0,
    helmet: Helmet.cap,
    helmetColor: 0xff2f5d50,
    shoulder: 22,
    waist: 11,
    hip: 22,
    thigh: 11,
    steel: true,
  ),
  RiderLook(
    id: 'm-climber',
    name: 'Climber',
    woman: false,
    skin: 0xffd9a07a,
    hair: Hair.short,
    hairColor: 0xff4a2a16,
    jersey: 0xff2f6fd8,
    helmet: Helmet.road,
    helmetColor: 0xfff4f4f8,
    shoulder: 28,
    waist: 16,
    hip: 17,
    thigh: 10.5,
  ),
  RiderLook(
    id: 'm-sprinter',
    name: 'Sprinter',
    woman: false,
    skin: 0xffc6845c,
    hair: Hair.short,
    hairColor: 0xff2a1a10,
    jersey: 0xffd8362f,
    helmet: Helmet.aero,
    helmetColor: 0xff20222e,
    shoulder: 36,
    waist: 22,
    hip: 21,
    thigh: 15,
  ),
  RiderLook(
    id: 'm-rouleur',
    name: 'Rouleur',
    woman: false,
    skin: 0xff7a4a30,
    hair: Hair.short,
    hairColor: 0xff171010,
    jersey: 0xff7a4fd0,
    helmet: Helmet.road,
    helmetColor: 0xffffb02e,
    shoulder: 32,
    waist: 19,
    hip: 19,
    thigh: 12.5,
  ),
  RiderLook(
    id: 'm-classic',
    name: 'Classic',
    woman: false,
    skin: 0xffe3b08c,
    hair: Hair.short,
    hairColor: 0xff8c8c8c,
    jersey: 0xffe8dcc0,
    helmet: Helmet.cap,
    helmetColor: 0xff8c2f2a,
    shoulder: 30,
    waist: 19,
    hip: 18,
    thigh: 12,
    steel: true,
  ),
];

/// The rider with this [id], or the first if there is none.
RiderLook riderLook(String? id) =>
    riderLooks.firstWhere((r) => r.id == id, orElse: () => riderLooks.first);

/// Jerseys to choose from instead of the rider's own.
const jerseyColors = [
  0xff1d9e75,
  0xffd8362f,
  0xff2f6fd8,
  0xfff0862f,
  0xffd8508f,
  0xff7a4fd0,
];

/// The part of the drawing that holds the rider, with the road under the
/// wheel at [riderFoot]. It is wide
/// enough for the bar and the elbows of a sprinter, who swings the bike.
const riderBox = Rect.fromLTRB(24, 22, 176, 296);
const riderFoot = Offset(100, 290);

/// How tall a rider stands in the drawing's units.
const riderHeight = 235.0;

/// How a rider is moving, seen from behind.
enum Pose {
  rolling(
    'Rolling',
    lift: 0,
    torso: 49,
    rock: 0,
    sway: 0.8,
    handX: 37,
    handY: 143,
    elbow: 11,
    head: 24,
    knee: 27,
  ),
  climbing(
    'Climbing, seated',
    lift: 0,
    torso: 66,
    rock: 0,
    sway: 5,
    handX: 16,
    handY: 138,
    elbow: 7,
    head: 29,
    knee: 28,
  ),
  standing(
    'Out of the saddle',
    lift: 22,
    torso: 61,
    rock: 0.06,
    sway: -6,
    handX: 37,
    handY: 143,
    elbow: 8,
    head: 25,
    knee: 27,
  ),
  sprinting(
    'Sprinting',
    lift: 14,
    torso: 36,
    rock: 0.17,
    sway: -7,
    handX: 38,
    handY: 158,
    elbow: 25,
    head: 17,
    knee: 29,
  ),

  /// Low on the bike with the legs still.
  tucked(
    'Descending',
    lift: 5,
    torso: 30,
    rock: 0,
    sway: 0,
    handX: 13,
    handY: 141,
    elbow: -4,
    head: 13,
    knee: 15,
  ),

  /// Waiting on the bike with a foot on the ground, three ways: just standing
  /// there, looking around, and having a drink.
  waiting(
    'Waiting',
    lift: 0,
    torso: 56,
    rock: 0,
    sway: 0,
    handX: 37,
    handY: 143,
    elbow: 11,
    head: 25,
    knee: 27,
  ),
  looking(
    'Looking around',
    lift: 0,
    torso: 56,
    rock: 0,
    sway: 0,
    handX: 37,
    handY: 143,
    elbow: 11,
    head: 25,
    knee: 27,
  ),
  sipping(
    'Having a drink',
    lift: 0,
    torso: 56,
    rock: 0,
    sway: 0,
    handX: 37,
    handY: 143,
    elbow: 11,
    head: 25,
    knee: 27,
  );

  const Pose(
    this.label, {
    required this.lift,
    required this.torso,
    required this.rock,
    required this.sway,
    required this.handX,
    required this.handY,
    required this.elbow,
    required this.head,
    required this.knee,
  });

  final String label;

  /// Hips above the saddle, and hip to shoulder, which is short when bent low.
  final double lift;
  final double torso;

  /// How far the bike swings, in radians, and how far the body moves.
  final double rock;
  final double sway;

  /// Where the hands hold the bar, and how far out the elbows go.
  final double handX;
  final double handY;
  final double elbow;

  /// Shoulders to head, and how far out the knees are.
  final double head;
  final double knee;

  /// Whether the rider stands still with a foot on the ground.
  bool get waits => this == waiting || this == looking || this == sipping;

  /// Seconds one go of the waiting movement takes, and so how long the rider
  /// stays in it before another one is picked.
  double get spell => switch (this) {
    waiting => 8,
    looking => 6,
    sipping => 6,
    _ => 0,
  };

  /// Seconds the drawing takes to go round once.
  double get loop => this == waiting ? 4 : 6;
}

const _shorts = 0xff171a2e;
const _dark = 0xff15161f;

/// Draws [look] in [pose] at one moment of the pedal stroke, [phase] running
/// from 0 to 1. A tucked rider does not pedal, and only the hair moves.
void paintRider(
  Canvas c,
  RiderLook look,
  Color jersey,
  double phase, {
  Pose pose = Pose.rolling,
}) {
  final flutter = phase * 2 * pi;
  final tucked = pose == Pose.tucked;
  final waits = pose.waits;
  final turn = tucked || waits ? 0.0 : flutter;
  final rock = sin(turn);
  // Waiting, the bike leans over to the foot on the ground.
  final lean = waits ? -0.07 : rock * pose.rock;
  final breath = waits ? sin(flutter) : 0.0;
  final sip = pose == Pose.sipping ? _sipAt(phase) : 0.0;
  // Looking around: -1 turned all the way left, 1 all the way right.
  // Having a drink, the face turns to the bottle.
  final gaze = pose == Pose.looking
      ? sin(flutter)
      : pose == Pose.sipping
      ? 0.9 * sip
      : 0.0;
  final hipY = 158 - pose.lift;
  final shY = hipY - pose.torso - breath;
  // Having a drink, the chin goes up a little.
  final headY = shY - pose.head - 3 * sip;
  // How much shorter than upright the back looks.
  final squash = pose.torso / 58;
  final sway = waits ? -5.0 : sin(turn) * pose.sway;
  final cx = 100 + sway;
  // The head turns more than it moves: it only slides a little.
  final headX = cx + lean * 20 + gaze * 3;
  final skin = Color(look.skin);
  final frame = Color(look.steel ? 0xffb9c3cf : 0xff23263a);
  const white = Color(0xffffffff);

  Paint fill(Color color) => Paint()..color = color;
  void line(
    double x1,
    double y1,
    double x2,
    double y2,
    double w,
    Color color,
  ) => c.drawLine(
    Offset(x1, y1),
    Offset(x2, y2),
    Paint()
      ..color = color
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round,
  );
  void oval(double x, double y, double rx, double ry, Color color) =>
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
        fill(color),
      );

  /// Light from the left, shade to the right, within [path].
  void shade(Path path, double left, double right) => c.drawPath(
    path,
    Paint()
      ..shader = Gradient.linear(
        Offset(left, 0),
        Offset(right, 0),
        const [Color(0x38ffffff), Color(0x00ffffff), Color(0x61000000)],
        const [0, 0.45, 1],
      ),
  );

  void limb(
    double x1,
    double y1,
    double r1,
    double x2,
    double y2,
    double r2,
    Color color,
  ) {
    final a = atan2(y2 - y1, x2 - x1);
    final path = Path()
      ..arcTo(
        Rect.fromCircle(center: Offset(x1, y1), radius: r1),
        a + pi / 2,
        pi,
        true,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset(x2, y2), radius: r2),
        a - pi / 2,
        pi,
        false,
      )
      ..close();
    c.drawPath(path, fill(color));
    final m = max(r1, r2);
    shade(path, (x1 + x2) / 2 - m, (x1 + x2) / 2 + m);
  }

  /// A starting point and then threes: two controls and where to.
  Path curve(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 6) {
      path.cubicTo(p[i], p[i + 1], p[i + 2], p[i + 3], p[i + 4], p[i + 5]);
    }
    return path..close();
  }

  /// The bike swings under a rider who is out of the saddle.
  void leaning(void Function() draw) {
    c
      ..save()
      ..translate(riderFoot.dx, riderFoot.dy)
      ..rotate(lean)
      ..translate(-riderFoot.dx, -riderFoot.dy);
    draw();
    c.restore();
  }

  leaning(() {
    line(62, 138, 138, 138, 6, const Color(_dark));
    line(62, 138, 60, 152, 6, const Color(_dark));
    line(138, 138, 140, 152, 6, const Color(_dark));
  });

  // Arms reach forward to the bar. Having a drink, the right hand comes up
  // beside the head with the bottle.
  final arm = look.woman ? 0.85 : 1.0;
  final drink = Offset(headX + 24, headY + 5);
  Offset? bottle;
  for (final s in const [-1.0, 1.0]) {
    final sx = cx + s * (look.shoulder - 3);
    final ex = 100 + s * (look.shoulder + pose.elbow) + sway * 0.5;
    final bar = pose.handY;
    final barX = 100 + s * pose.handX + lean * (riderFoot.dy - bar);
    final raised = s > 0 ? sip : 0.0;
    final hy = bar + (drink.dy - bar) * raised;
    final hx = barX + (drink.dx - barX) * raised;
    if (raised > 0.02) bottle = Offset(hx, hy);
    final ey = (shY + hy) / 2 + 5;
    limb(ex, ey, 6 * arm, hx, hy, 4.5 * arm, skin);
    limb(sx, shY + 6, 9 * arm, ex, ey, 6 * arm, skin);
    limb(
      sx,
      shY + 6,
      10 * arm,
      sx + (ex - sx) * 0.55,
      shY + 6 + (ey - shY - 6) * 0.55,
      8 * arm,
      jersey,
    );
    oval(hx, hy, 6, 5, const Color(_dark));
  }

  // Legs.
  for (final s in const [-1.0, 1.0]) {
    final a = turn + (s > 0 ? pi : 0);
    // 1 at the top of the stroke. Waiting, one foot rests on the lowest pedal.
    final up = waits ? 0.0 : (1 + sin(a)) / 2;
    final grounded = waits && s < 0;
    final footY = grounded ? 281.0 : 268 - up * 46 + rock * s * pose.rock * 30;
    final footX = grounded
        ? 100 + s * 40
        : 100 + s * 25 + lean * (riderFoot.dy - footY);
    final hx = cx + s * (look.hip - 6);
    final hy = hipY + s * sin(turn) * 2.5;
    final kx =
        100 +
        s * (pose.knee + (tucked ? 0 : up * 9) + (grounded ? 6 : 0)) +
        sway * 0.4;
    final ky = (hy + footY) / 2 - 2 - up * 13;
    final ax = footX;
    final ay = footY - 12;
    limb(kx, ky, look.thigh * 0.62, ax, ay, 4.6, skin);
    // The calf.
    oval(
      kx + (ax - kx) * 0.3 + s * 1.5,
      ky + (ay - ky) * 0.3,
      look.thigh * 0.56,
      16,
      skin,
    );
    limb(ax, ay - 3, 4.8, ax, ay + 7, 4.8, const Color(0xfff4f4f8));
    line(footX - 9, footY + 7, footX + 9, footY + 7, 4, const Color(_dark));
    c.drawRRect(
      RRect.fromLTRBR(
        footX - 9,
        footY - 6,
        footX + 9,
        footY + 8,
        const Radius.circular(5),
      ),
      fill(const Color(0xffe9ebf2)),
    );
    line(footX - 5, footY + 1, footX + 5, footY + 1, 2.5, jersey);
    limb(hx, hy, look.thigh, kx, ky, look.thigh * 0.66, skin);
    final tx = hx + (kx - hx) * 0.72;
    final ty = hy + (ky - hy) * 0.72;
    limb(
      hx,
      hy,
      look.thigh + 1.2,
      tx,
      ty,
      look.thigh * 0.82,
      const Color(_shorts),
    );
    line(
      hx + s * look.thigh * 0.8,
      hy,
      tx + s * look.thigh * 0.55,
      ty,
      2.5,
      jersey,
    );
  }

  // Seat tube and saddle.
  leaning(() {
    line(100, 168, 100, 204, 7, frame);
    line(94, 236, 100, 196, 5, frame);
    line(106, 236, 100, 196, 5, frame);
    c.drawRRect(
      RRect.fromLTRBR(88, 159, 112, 173, const Radius.circular(8)),
      fill(Color(look.steel ? 0xff8a5a35 : _dark)),
    );
  });

  // Seat of the shorts.
  final h = look.hip;
  final w = look.shoulder;
  final waist = look.waist;
  c.drawPath(
    Path()..addPolygon([
      Offset(cx - h - 1, hipY - 12),
      Offset(cx - h - 5, hipY + 12),
      Offset(cx - 8, hipY + 16),
      Offset(cx, hipY + 7),
      Offset(cx + 8, hipY + 16),
      Offset(cx + h + 5, hipY + 12),
      Offset(cx + h + 1, hipY - 12),
      Offset(cx + 6, hipY - 18),
      Offset(cx - 6, hipY - 18),
    ], true),
    fill(const Color(_shorts)),
  );

  // The back, drawn in at the waist.
  final waistY = hipY - 28 * squash;
  final sideY = shY + 24 * squash;
  final back = curve([
    cx - h - 1, hipY - 8, //
    cx - waist, waistY, cx - w - 3, sideY, cx - w, shY + 2,
    cx - w + 4, shY - 10, cx - 12, shY - 15, cx, shY - 15,
    cx + 12, shY - 15, cx + w - 4, shY - 10, cx + w, shY + 2,
    cx + w + 3, sideY, cx + waist, waistY, cx + h + 1, hipY - 8,
    cx + 8, hipY - 4, cx - 8, hipY - 4, cx - h - 1, hipY - 8,
  ]);
  c.drawPath(back, fill(jersey));
  shade(back, cx - w, cx + w);
  c
    ..save()
    ..clipPath(back);
  if (look.steel) {
    c
      ..drawRect(
        Rect.fromLTWH(cx - 60, shY + 9 * squash, 120, 10),
        fill(const Color(0xff8c2f2a)),
      )
      ..drawRect(
        Rect.fromLTWH(cx - 60, shY + 22 * squash, 120, 4),
        fill(frame),
      );
  } else {
    c.drawRect(
      Rect.fromLTWH(cx - 60, shY + 9 * squash, 120, 5),
      fill(const Color(0xd9ffffff)),
    );
  }
  c.restore();
  // Pockets and the start number.
  final pocketY = hipY - 22 * squash;
  line(cx - h + 3, pocketY, cx + h - 3, pocketY, 1.6, const Color(0x66000000));
  final numberY = hipY - 20 * squash - 1;
  c.drawRect(Rect.fromLTWH(cx - 9, numberY, 18, 12), fill(white));
  line(cx - 3, numberY + 3, cx - 3, numberY + 9, 2.4, const Color(_dark));
  line(cx + 3, numberY + 3, cx + 3, numberY + 9, 2.4, const Color(_dark));

  // Head. Looking around, it turns more than it moves.
  final hx = headX;
  final hairColor = Color(look.hairColor);
  // Bent low, the shoulders hide the neck.
  if (shY - 2 > headY + 10) {
    limb(
      cx + lean * 10,
      shY - 2,
      look.woman ? 6.5 : 8.5,
      hx,
      headY + 10,
      7,
      skin,
    );
  }
  oval(hx - 14 + gaze * 2, headY + 8, 3.5, 5, skin);
  oval(hx + 14 + gaze * 2, headY + 8, 3.5, 5, skin);
  // Turned, the cheek shows at the side the face looks to.
  if (gaze.abs() > 0.15) {
    oval(hx + gaze * 12, headY + 11, 3.5 + 2 * gaze.abs(), 7, skin);
  }
  oval(hx, headY + 5, 13.5, 15, hairColor);
  if (look.hair == Hair.bob) {
    c.drawPath(
      curve([
        hx - 18, headY - 2, //
        hx - 28, headY + 30, hx - 24, headY + 40, hx - 9, headY + 33,
        hx - 4, headY + 39, hx + 4, headY + 39, hx + 9, headY + 33,
        hx + 24, headY + 40, hx + 28, headY + 30, hx + 18, headY - 2,
        hx + 8, headY - 8, hx - 8, headY - 8, hx - 18, headY - 2,
      ]),
      fill(hairColor),
    );
  }

  switch (look.helmet) {
    case Helmet.aero:
      final shell = curve([
        hx - 17, headY + 7, //
        hx - 22, headY - 26, hx + 22, headY - 26, hx + 17, headY + 7,
        hx + 9, headY + 9, hx + 5, headY + 19, hx, headY + 21,
        hx - 5, headY + 19, hx - 9, headY + 9, hx - 17, headY + 7,
      ]);
      c.drawPath(shell, fill(Color(look.helmetColor)));
      shade(shell, hx - 18, hx + 18);
      line(hx, headY - 14, hx, headY + 16, 3, jersey);
    case Helmet.cap:
      final crown = curve([
        hx - 15, headY + 3, //
        hx - 18, headY - 24, hx + 18, headY - 24, hx + 15, headY + 3,
        hx + 5, headY + 7, hx - 5, headY + 7, hx - 15, headY + 3,
      ]);
      c.drawPath(crown, fill(Color(look.helmetColor)));
      shade(crown, hx - 16, hx + 16);
      line(
        hx - 14,
        headY + 3,
        hx + 14,
        headY + 3,
        3.5,
        const Color(0xffe8dcc0),
      );
      line(hx, headY - 14, hx, headY + 1, 3, const Color(0xffe8dcc0));
    case Helmet.road:
      final shell = curve([
        hx - 17, headY + 6, //
        hx - 23, headY - 29, hx + 23, headY - 29, hx + 17, headY + 6,
        hx + 9, headY + 11, hx - 9, headY + 11, hx - 17, headY + 6,
      ]);
      c.drawPath(shell, fill(Color(look.helmetColor)));
      shade(shell, hx - 18, hx + 18);
      for (final v in const [-9.0, 0.0, 9.0]) {
        line(
          hx + v * 0.8,
          headY - 12,
          hx + v,
          headY,
          3.6,
          const Color(0x8c000000),
        );
      }
      line(hx - 16, headY + 6, hx + 16, headY + 6, 2.5, jersey);
  }

  // Long hair falls over the back, and swings.
  final windy = tucked || pose == Pose.sprinting;
  final swing =
      (waits ? sin(flutter) * 1.5 : sin(flutter * 2) * (windy ? 6 : 3)) +
      lean * 55;
  switch (look.hair) {
    case Hair.ponytail:
      limb(hx, headY + 8, 10, hx + swing * 1.4, headY + 40, 9, hairColor);
      limb(
        hx + swing * 1.4,
        headY + 40,
        9,
        hx + swing * 2.2,
        headY + 66,
        2.5,
        hairColor,
      );
      oval(hx + swing * 0.1, headY + 12, 7, 3.5, jersey);
    case Hair.braid:
      for (var i = 0; i < 9; i++) {
        final t = i / 8;
        oval(
          hx + swing * 1.6 * t * t + (i.isOdd ? 1.5 : -1.5),
          headY + 10 + i * 7.4,
          9 - t * 4.5,
          6,
          hairColor,
        );
      }
      oval(hx + swing * 1.6, headY + 73, 5, 3.5, jersey);
    case Hair.curls:
      for (var i = 0; i < 11; i++) {
        final a = pi * (i / 10);
        oval(
          hx - cos(a) * 23 + swing * 0.4 * sin(a),
          headY + 8 + sin(a) * 25,
          10.5,
          10.5,
          hairColor,
        );
      }
      oval(hx + swing * 0.4, headY + 21, 21, 15, hairColor);
    case Hair.short || Hair.bob:
  }

  final held = bottle;
  if (held != null) {
    // Tipped up with the mouth at the cheek the face is turned to.
    c
      ..save()
      ..translate(held.dx, held.dy)
      ..rotate(-pi / 2 - 3 * pi / 4 * sip);
    c.drawRRect(
      RRect.fromLTRBR(-18, -4.5, 11, 4.5, const Radius.circular(3.5)),
      fill(const Color(0xfff2f4fa)),
    );
    c.drawRect(
      const Rect.fromLTRB(11, -3, 16, 3),
      fill(const Color(0xff2f8fe0)),
    );
    line(-14, -1.5, 7, -1.5, 1.6, const Color(0x552f8fe0));
    c.restore();
    oval(held.dx, held.dy, 6, 5, const Color(_dark));
  }

  // The rear wheel is nearest of all.
  leaning(() {
    oval(100, 237, 8.5, 53, const Color(0xff101018));
    oval(100, 237, 4.2, 45, Color(look.steel ? 0xffc9ced8 : 0xff34384f));
    line(98.6, 196, 98.6, 280, 1.2, const Color(0x59ffffff));
    line(100, 232, 100, 244, 15, const Color(0xff6d7286));
    line(108, 232, 110, 252, 5, const Color(0xff8d93a8));
    oval(110, 254, 3.5, 5, const Color(0xff2a2c3c));
    line(93, 237, 100, 196, 3.5, frame);
    line(107, 237, 100, 196, 3.5, frame);
    c.drawRect(
      const Rect.fromLTWH(96, 183, 8, 6),
      fill(const Color(0xffff3b30)),
    );
  });
}

/// How far the hand has come up for a drink, 0 to 1, at [phase] of the spell: it
/// rises, stays, and goes down again, and rests on the bar either side.
double _sipAt(double phase) {
  double ease(double t) => t * t * (3 - 2 * t);
  if (phase < 0.12 || phase > 0.82) return 0;
  if (phase < 0.32) return ease((phase - 0.12) / 0.2);
  if (phase < 0.62) return 1;
  return 1 - ease((phase - 0.62) / 0.2);
}

/// One pedal turn of a rider in one pose, kept as pictures side by side.
class RiderSprite {
  RiderSprite(
    RiderLook look,
    Color jersey, {
    required Pose pose,
    required this.frames,
    required double scale,
  }) : _width = (riderBox.width * scale).ceilToDouble(),
       _height = (riderBox.height * scale).ceilToDouble() {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    for (var i = 0; i < frames; i++) {
      canvas
        ..save()
        ..translate((i % _across) * _width, (i ~/ _across) * _height)
        ..clipRect(Rect.fromLTWH(0, 0, _width, _height))
        ..scale(scale)
        ..translate(-riderBox.left, -riderBox.top);
      paintRider(canvas, look, jersey, i / frames, pose: pose);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    _image = picture.toImageSync(
      (_width * _across).toInt(),
      (_height * (frames / _across).ceil()).toInt(),
    );
    picture.dispose();
  }

  static const _across = 8;

  final int frames;
  final double _width;
  final double _height;
  late final Image _image;

  /// Shows the rider with the wheel on [foot], [unit] logical pixels to one
  /// unit of the drawing.
  void paint(
    Canvas canvas,
    Offset foot,
    double unit,
    double phase,
    Paint paint,
  ) {
    final i = ((phase - phase.floorToDouble()) * frames).floor() % frames;
    canvas.drawImageRect(
      _image,
      Rect.fromLTWH(
        (i % _across) * _width,
        (i ~/ _across) * _height,
        _width,
        _height,
      ),
      Rect.fromLTRB(
        foot.dx + (riderBox.left - riderFoot.dx) * unit,
        foot.dy + (riderBox.top - riderFoot.dy) * unit,
        foot.dx + (riderBox.right - riderFoot.dx) * unit,
        foot.dy + (riderBox.bottom - riderFoot.dy) * unit,
      ),
      paint,
    );
  }

  void dispose() => _image.dispose();
}
