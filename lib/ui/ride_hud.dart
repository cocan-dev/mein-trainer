/// The pieces of a ride screen, which looks as it does on the TV: the road over
/// the whole screen, and the figures floating on it without boxes.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../trainer/trainer_controller.dart';
import 'effort.dart';
import 'heart_badge.dart';

const hudQuiet = Color(0xffdcd9f2);
const hudGreen = Color(0xff4fe08f);
const hudRed = Color(0xffff5a50);

TextStyle hudStyle(
  double size, {
  Color color = Colors.white,
  FontWeight weight = FontWeight.w800,
}) => TextStyle(
  fontSize: size,
  height: 1.05,
  color: color,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
  shadows: const [Shadow(color: Color(0xaa000000), blurRadius: 10)],
);

/// How big everything is drawn on a screen of this size.
double hudScale(Size size) => size.width > size.height
    ? (size.height / 430).clamp(0.72, 1.5)
    : min(size.width / 410, size.height / 860).clamp(0.72, 1.35);

/// Where the things of a ride go: what the ride is at the top left, the way out
/// at the top right, the rider's own numbers at the bottom. On a phone on its
/// side the numbers go to the right and [foot] stays on the left, as on the TV.
class HudLayout extends StatelessWidget {
  const HudLayout({
    super.key,
    required this.lead,
    required this.corner,
    required this.numbers,
    required this.foot,
    this.cheer,
  });

  final Widget lead;
  final Widget corner;
  final Widget numbers;

  /// The altitude profile, or the slope with its buttons.
  final Widget foot;

  /// What the coach says: a card on the empty road under the rider, flush over
  /// the numbers when upright and low at the left on its side. It takes no
  /// room of its own.
  final Widget? cheer;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final s = hudScale(size);
        final side = 20 * s, edge = 14 * s;
        if (size.width > size.height) {
          return Stack(
            children: [
              Positioned(
                left: side,
                top: edge,
                width: size.width * 0.46 - side,
                bottom: edge,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _shrinking(Alignment.topLeft, lead)),
                    SizedBox(height: 8 * s),
                    if (cheer != null)
                      SizedBox(
                        height: 0,
                        child: OverflowBox(
                          minHeight: 0,
                          maxHeight: double.infinity,
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 10 * s),
                            child: cheer,
                          ),
                        ),
                      ),
                    foot,
                  ],
                ),
              ),
              // As on the TV: the route at the top, the numbers at the bottom, all
              // lined up on the right edge. The numbers shrink to the room left.
              Positioned(
                right: side,
                top: edge,
                bottom: edge,
                width: size.width * 0.32,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    corner,
                    SizedBox(height: 8 * s),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomRight,
                        child: numbers,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return Stack(
          children: [
            Positioned(
              left: side,
              top: edge,
              width: size.width - side - 92 * s,
              height: size.height * 0.34,
              child: _shrinking(Alignment.topLeft, lead),
            ),
            Positioned(right: side * 0.7, top: edge, child: corner),
            Positioned(
              left: side,
              right: side,
              bottom: edge,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (cheer != null)
                    SizedBox(
                      height: 0,
                      child: OverflowBox(
                        minHeight: 0,
                        maxHeight: double.infinity,
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 10 * s),
                          child: cheer,
                        ),
                      ),
                    ),
                  numbers,
                  SizedBox(height: 12 * s),
                  foot,
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _shrinking(Alignment to, Widget child) => Align(
    alignment: to,
    child: FittedBox(fit: BoxFit.scaleDown, alignment: to, child: child),
  );
}

/// Darkness where the figures are, so they read on sky, grass or snow without
/// a box around them.
class HudShade extends StatelessWidget {
  const HudShade({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth > box.maxHeight) {
          Widget corner(Alignment at) => Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: at,
                  radius: 1.05,
                  colors: const [
                    Color(0xc4070918),
                    Color(0x80070918),
                    Color(0x00070918),
                  ],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          );
          return Stack(
            children: [
              corner(Alignment.topLeft),
              corner(Alignment.bottomLeft),
              corner(Alignment.bottomRight),
            ],
          );
        }
        return const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xb8070918),
                Color(0x00070918),
                Color(0x00070918),
                Color(0xd9070918),
                Color(0xee070918),
              ],
              stops: [0, 0.28, 0.54, 0.8, 1],
            ),
          ),
          child: SizedBox.expand(),
        );
      },
    ),
  );
}

/// A number with what it is under it.
class HudFigure extends StatelessWidget {
  const HudFigure(
    this.value,
    this.label, {
    super.key,
    required this.size,
    this.unit = '',
    this.color = Colors.white,
    this.icon,
    this.end = false,
  });

  /// Drawn before the number.
  final Widget? icon;

  /// Whether it lines up on the right.
  final bool end;
  final String value;
  final String unit;
  final String label;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      _beside(
        Text.rich(
          TextSpan(
            text: value,
            children: [
              if (unit.isNotEmpty)
                TextSpan(
                  text: unit,
                  style: hudStyle(size * 0.52, color: color),
                ),
            ],
          ),
          maxLines: 1,
          style: hudStyle(size, color: color),
        ),
      ),
      Text(
        label,
        maxLines: 1,
        style: hudStyle(
          max(11, size * 0.39),
          color: hudQuiet,
          weight: FontWeight.w500,
        ),
      ),
    ],
  );

  Widget _beside(Widget number) => icon == null
      ? number
      : Row(
          mainAxisSize: MainAxisSize.min,
          spacing: size * 0.12,
          children: [icon!, number],
        );
}

/// The power, large, with the effort in words and in place among the zones.
class HudPower extends StatelessWidget {
  const HudPower({
    super.key,
    required this.watts,
    required this.zone,
    required this.scale,
    this.target,
    this.end = false,
  });

  final int? watts;

  /// Whether it lines up on the right.
  final bool end;

  /// Null without an FTP, and then there are no zones to show.
  final PowerZone? zone;
  final double scale;

  /// The power to hold, in a workout.
  final int? target;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          watts?.toString() ?? '–',
          style: hudStyle(
            104 * s,
            color: zone?.color ?? Colors.white,
          ).copyWith(height: 0.95, letterSpacing: -3 * s),
        ),
        SizedBox(height: 4 * s),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 10 * s,
          children: [
            Text(
              zone == null ? 'watts' : 'watts · ${zone!.name}',
              style: hudStyle(15 * s, color: hudQuiet, weight: FontWeight.w500),
            ),
            if (target case final target?)
              Text(
                'of $target W',
                style: hudStyle(15 * s, weight: FontWeight.w700),
              ),
          ],
        ),
        if (zone case final zone?)
          Padding(
            padding: EdgeInsets.only(top: 6 * s),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4 * s,
              children: [
                for (final z in powerZones)
                  Container(
                    width: 21 * s,
                    height: (z == zone ? 9 : 5) * s,
                    decoration: BoxDecoration(
                      color: z.color.withValues(alpha: z == zone ? 1 : 0.35),
                      borderRadius: BorderRadius.circular(5 * s),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// What the rider is doing right now: the power large with the way to pause
/// beside it, and the smaller numbers in a row under it.
class HudNumbers extends StatelessWidget {
  const HudNumbers({
    super.key,
    required this.trainer,
    required this.heartRate,
    required this.ftp,
    required this.maxHeartRate,
    required this.scale,
    this.averagePower,
    this.target,
    this.onPower,
    this.powerLabel,
    this.keys = const [],
    this.more = const [],
    this.exactSpeed = false,
    this.also,
    this.onTheEdge = false,
  });

  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final int? ftp;
  final int? maxHeartRate;
  final double scale;

  /// Decides the zone where given; steadier than the power itself.
  final ValueListenable<int?>? averagePower;

  /// The power to hold, in a workout.
  final int? target;

  /// A tap on the power, named [powerLabel].
  final VoidCallback? onPower;
  final String? powerLabel;

  /// Buttons stacked above the pause button.
  final List<Widget> keys;

  /// Figures after the heart rate, the cadence and the speed.
  final List<Widget> more;

  /// Whether the speed is shown to a tenth.
  final bool exactSpeed;

  /// What else the numbers change with.
  final Listenable? also;

  /// For a screen on its side: everything lines up on the right edge, with the
  /// pause key last in the corner, and the numbers are drawn smaller.
  final bool onTheEdge;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      trainer.power,
      trainer.cadence,
      trainer.speed,
      trainer.slope,
      heartRate.strap,
      heartRate.bpm,
      ?averagePower,
      ?also,
    ]),
    builder: (context, _) {
      final s = scale;
      final watts = trainer.power.value;
      final held = averagePower == null ? watts : averagePower!.value;
      final bpm = heartRate.bpm.value;
      final pulse = bpm == null || maxHeartRate == null
          ? null
          : heartZone(bpm, maxHeartRate!);
      final speed = trainer.speed.value;
      final zone = held == null || ftp == null ? null : powerZone(held, ftp!);
      final edge = onTheEdge;
      Widget power = edge
          ? HudPower(
              watts: watts,
              zone: zone,
              target: target,
              scale: s * 0.8,
              end: true,
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: HudPower(
                watts: watts,
                zone: zone,
                target: target,
                scale: s,
              ),
            );
      power = onPower == null
          ? IgnorePointer(child: power)
          : Semantics(
              button: true,
              label: powerLabel,
              child: GestureDetector(onTap: onPower, child: power),
            );
      final pause = HudKey(
        label: 'Pause',
        icon: Icons.pause_rounded,
        size: (edge ? 56 : 72) * s,
        onPressed: () => trainer.paused.value = true,
      );
      final figures = [
        // Without a strap there is no heart rate to show.
        if (heartRate.strap.value != null)
          HudFigure(
            bpm?.toString() ?? '–',
            pulse?.name ?? 'heart',
            size: 34 * s,
            color: pulse?.color ?? Colors.white,
            end: edge,
            icon: HeartBadge(
              bpm: heartRate.bpm,
              maxHeartRate: maxHeartRate,
              size: 30 * s,
            ),
          ),
        HudFigure(
          trainer.cadence.value?.toString() ?? '–',
          'rpm',
          size: 34 * s,
          end: edge,
        ),
        HudFigure(
          speed == null
              ? '–'
              : exactSpeed
              ? speed.toStringAsFixed(1)
              : '${speed.round()}',
          'km/h',
          size: 34 * s,
          end: edge,
        ),
        ...more,
      ];
      if (edge) {
        // As on the TV: lined up on the right. The pause key ends the column,
        // in the corner where the thumb rests.
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 8 * s,
          children: [
            ...keys,
            power,
            IgnorePointer(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 18 * s,
                children: figures,
              ),
            ),
            SizedBox(height: 4 * s),
            pause,
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: power),
              SizedBox(width: 12 * s),
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10 * s,
                children: [...keys, pause],
              ),
            ],
          ),
          SizedBox(height: 16 * s),
          IgnorePointer(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 22 * s,
                children: figures,
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A see-through button on the picture. Large on purpose: it is pressed
/// mid-effort with sweaty hands.
class HudKey extends StatefulWidget {
  const HudKey({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.size = 66,
    this.repeats = false,
    this.caption,
  });

  /// What the button does, for a screen reader and the tooltip.
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;

  /// Whether holding it down presses it again and again.
  final bool repeats;

  /// The name written under the button, where the icon alone does not say it.
  final String? caption;

  @override
  State<HudKey> createState() => _HudKeyState();
}

class _HudKeyState extends State<HudKey> {
  static const _every = Duration(milliseconds: 150);

  Timer? _timer;

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _hold() {
    widget.onPressed?.call();
    // Reads the widget each time: the button may have become disabled.
    _timer = Timer.periodic(_every, (_) => widget.onPressed?.call());
  }

  void _release() => _timer?.cancel();

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final repeats = widget.repeats && enabled;
    final size = widget.size;
    final button = GestureDetector(
      onLongPressStart: repeats ? (_) => _hold() : null,
      onLongPressEnd: repeats ? (_) => _release() : null,
      onLongPressCancel: repeats ? _release : null,
      child: Material(
        color: const Color(0x33ffffff),
        shape: const CircleBorder(
          side: BorderSide(color: Color(0x55ffffff), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onPressed,
          child: SizedBox.square(
            dimension: size,
            child: Icon(widget.icon, size: size * 0.48, color: Colors.white),
          ),
        ),
      ),
    );
    return Tooltip(
      message: widget.label,
      // Holding the button down is for repeating, not for the name.
      triggerMode: TooltipTriggerMode.manual,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: widget.caption == null
              ? button
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    button,
                    Text(
                      widget.caption!,
                      textScaler: TextScaler.noScaling,
                      style: hudStyle(
                        size * 0.2,
                        color: hudQuiet,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
