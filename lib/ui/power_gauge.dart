import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import 'effort.dart';
import 'heart_badge.dart';
import 'live_text.dart';

/// The big power number inside a dial of the effort zones, with the heart rate
/// below it when there is a strap. Tapping it changes the FTP, once there is
/// one.
class PowerGauge extends StatelessWidget {
  const PowerGauge({
    super.key,
    required this.power,
    required this.averagePower,
    required this.ftp,
    required this.onSetFtp,
    required this.heartRate,
    required this.maxHeartRate,
    required this.target,
  });

  /// The gauge is laid out at this size and scaled to the room there is.
  static const size = Size(200, 204);

  final ValueListenable<int?> power;

  /// Decides the zone; steadier than [power].
  final ValueListenable<int?> averagePower;
  final ValueListenable<int?> ftp;
  final VoidCallback? onSetFtp;
  final HeartRateMonitor heartRate;

  /// Decides the heart rate zone; null when the rider has not said.
  final ValueListenable<int?> maxHeartRate;

  /// The power to hold in a workout; null while riding freely.
  final ValueListenable<int?> target;

  @override
  Widget build(BuildContext context) {
    final number = Positioned(
      left: 26,
      right: 26,
      top: 62,
      height: 70,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RepaintBoundary(
          child: LiveText<int?>(
            power,
            (watts) => watts?.toString() ?? '–',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 68,
              height: 1,
              letterSpacing: -2,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
    final heart = Positioned(
      left: 0,
      right: 0,
      top: 147,
      height: 30,
      child: ListenableBuilder(
        listenable: Listenable.merge([heartRate.strap, maxHeartRate]),
        builder: (context, _) => heartRate.strap.value == null
            ? const SizedBox.shrink()
            : FittedBox(
                child: HeartBadge(
                  bpm: heartRate.bpm,
                  maxHeartRate: maxHeartRate.value,
                ),
              ),
      ),
    );
    final heartZoneName = Positioned(
      left: 0,
      right: 0,
      top: 182,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          heartRate.strap,
          heartRate.bpm,
          maxHeartRate,
        ]),
        builder: (context, _) {
          final bpm = heartRate.bpm.value;
          final max = maxHeartRate.value;
          if (heartRate.strap.value == null || bpm == null || max == null) {
            return const SizedBox.shrink();
          }
          final zone = heartZone(bpm, max);
          return Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: zone.color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 1,
                ),
                child: Text(
                  'Z${zone.number} · ${zone.name}',
                  style: const TextStyle(
                    color: Color(0xff101418),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    return FittedBox(
      // The whole gauge grows with the screen, so the system text size is not
      // applied a second time.
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: size,
          child: ListenableBuilder(
            listenable: Listenable.merge([averagePower, ftp, target]),
            builder: (context, _) {
              final limit = ftp.value;
              final watts = averagePower.value;
              final zone = limit == null || watts == null
                  ? null
                  : powerZone(watts, limit);
              final goal = target.value;
              final goalZone = limit == null || goal == null
                  ? null
                  : powerZone(goal, limit);
              final dial = Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _DialPainter(
                        zone: zone?.number,
                        position: zone == null
                            ? null
                            : gaugePosition(watts!, limit!),
                        plain: limit == null,
                        target: limit == null || goal == null
                            ? null
                            : gaugePosition(goal, limit),
                      ),
                    ),
                  ),
                  number,
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 132,
                    child: Text(
                      goal != null
                          ? 'of $goal W'
                          : zone == null
                          ? 'watts'
                          : 'watts · ${zone.name}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color:
                            (goal != null ? goalZone : zone)?.color ??
                            Colors.white70,
                        fontSize: goal != null ? 13 : 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  heart,
                  heartZoneName,
                ],
              );
              if (limit == null || onSetFtp == null) return dial;
              return Semantics(
                button: true,
                label: 'Change FTP, now $limit watts',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onSetFtp,
                  child: dial,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// An open ring with one stretch per zone; the current one stands out.
class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.zone,
    required this.position,
    required this.plain,
    required this.target,
  });

  /// Where the target sits on the ring, from 0 to 1.
  final double? target;

  final int? zone;
  final double? position;

  /// Without an FTP there are no zones to show.
  final bool plain;

  static const _center = Offset(100, 96);
  static const _radius = 86.0;
  static const _start = 145 * pi / 180;
  static const _sweep = 250 * pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Rect.fromCircle(center: _center, radius: _radius);
    final line = Paint()..style = PaintingStyle.stroke;
    if (plain) {
      canvas.drawArc(
        ring,
        _start,
        _sweep,
        false,
        line
          ..strokeWidth = 8
          ..color = Colors.white24,
      );
      return;
    }
    const gap = 0.025;
    final each = _sweep / powerZones.length;
    for (final z in powerZones) {
      final current = z.number == zone;
      canvas.drawArc(
        ring,
        _start + (z.number - 1) * each + gap / 2,
        each - gap,
        false,
        line
          ..strokeWidth = current ? 13 : 8
          ..color = current ? z.color : z.color.withValues(alpha: 0.32),
      );
    }
    final aim = target;
    if (aim != null) {
      // A mark across the ring, for the needle to be brought to.
      final angle = _start + _sweep * aim;
      final way = Offset(cos(angle), sin(angle));
      canvas.drawLine(
        _center + way * (_radius - 11),
        _center + way * (_radius + 9),
        Paint()
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round
          ..color = Colors.white,
      );
    }
    final at = position;
    if (at == null) return;
    final angle = _start + _sweep * at;
    final dot = _center + Offset(cos(angle), sin(angle)) * _radius;
    canvas
      ..drawCircle(dot, 7, Paint()..color = const Color(0xff080b26))
      ..drawCircle(dot, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.zone != zone ||
      old.position != position ||
      old.plain != plain ||
      old.target != target;
}
