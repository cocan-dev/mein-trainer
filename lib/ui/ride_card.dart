import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import 'effort.dart';
import 'format.dart';

/// One ride in the history: what it was, and a picture to tell it apart.
class RideCard extends StatelessWidget {
  const RideCard({
    super.key,
    required this.ride,
    required this.ftp,
    required this.now,
    required this.onTap,
  });

  final Ride ride;
  final int? ftp;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                ride.label?.name ?? 'Ride',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatDay(ride.start, now)}, ${formatTime(ride.start)} · '
                '${formatLength(ride.movingTime)} · '
                '${(ride.distanceM / 1000).toStringAsFixed(1)} km',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: SizedBox(
                  height: 40,
                  child: CustomPaint(
                    painter: ride.label?.kind == RideKind.route
                        ? _HillGraph(ride)
                        : PowerGraph(ride, ftp, theme.colorScheme.primary),
                  ),
                ),
              ),
              if (!ride.saved)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Not saved: recording was interrupted',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the colors of a power graph mean.
class EffortLegend extends StatelessWidget {
  const EffortLegend({super.key});

  static const _names = ['easy', 'steady', 'brisk', 'hard', 'very hard'];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        for (final (i, zone) in powerZones.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: zone.color,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const SizedBox.square(dimension: 10),
              ),
              Text(_names[i], style: style),
            ],
          ),
      ],
    );
  }
}

/// The hills of a route ride, worked out from the slopes on the way.
class _HillGraph extends CustomPainter {
  _HillGraph(this.ride);

  static const _parts = 64;

  final Ride ride;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = ride.samples;
    final length = ride.distanceM;
    if (samples.length < 2 || length <= 0) return;
    final heights = List.filled(_parts + 1, 0.0);
    var height = 0.0, part = 1;
    for (var i = 1; i < samples.length && part <= _parts; i++) {
      final step = samples[i].distanceM - samples[i - 1].distanceM;
      if (step > 0) height += step * samples[i].slopePercent / 100;
      while (part <= _parts && samples[i].distanceM >= length * part / _parts) {
        heights[part++] = height;
      }
    }
    for (; part <= _parts; part++) {
      heights[part] = height;
    }
    final low = heights.reduce(min);
    // Small differences in height must not look like mountains.
    final rise = max(100.0, heights.reduce(max) - low);
    double y(int i) =>
        size.height - 4 - (heights[i] - low) / rise * (size.height - 6);
    final piece = length / _parts;
    for (var i = 0; i < _parts; i++) {
      final left = i * size.width / _parts;
      final right = (i + 1) * size.width / _parts + 0.5;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(left, size.height),
          Offset(left, y(i)),
          Offset(right, y(i + 1)),
          Offset(right, size.height),
        ], true),
        Paint()
          ..color = gradeColor((heights[i + 1] - heights[i]) / piece * 100),
      );
    }
  }

  @override
  bool shouldRepaint(_HillGraph old) => old.ride != ride;
}

/// Bars of average power, each in the color of its zone when the FTP is known.
class PowerGraph extends CustomPainter {
  PowerGraph(this.ride, this.ftp, this.plain);

  static const _bars = 32;

  final Ride ride;
  final int? ftp;
  final Color plain;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = ride.samples;
    final count = min(_bars, samples.length);
    if (count == 0) return;
    final watts = [
      for (var i = 0; i < count; i++)
        _average(
          i * samples.length ~/ count,
          (i + 1) * samples.length ~/ count,
        ),
    ];
    final highest = max(1, watts.reduce(max));
    final width = size.width / _bars;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final height = max(2.0, size.height * watts[i] / highest);
      final limit = ftp;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * width, size.height - height, width - 2, height),
          const Radius.circular(2),
        ),
        paint..color = limit == null ? plain : powerZone(watts[i], limit).color,
      );
    }
  }

  int _average(int from, int to) {
    var sum = 0;
    for (var i = from; i < to; i++) {
      sum += ride.samples[i].powerW ?? 0;
    }
    return (sum / (to - from)).round();
  }

  @override
  bool shouldRepaint(PowerGraph old) =>
      old.ride != ride || old.ftp != ftp || old.plain != plain;
}
