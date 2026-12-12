import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import 'effort.dart';
import 'format.dart';

/// One ride in the history, with a graph of its power to tell it apart.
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
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final power = ride.averagePowerW;
    final cadence = ride.averageCadenceRpm;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      '${formatDay(ride.start, now)}, '
                      '${formatTime(ride.start)}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    formatDuration(ride.movingTime),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
              ExcludeSemantics(
                child: SizedBox(
                  height: 36,
                  child: CustomPaint(
                    painter: _PowerGraph(ride, ftp, theme.colorScheme.primary),
                  ),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text('${formatKm(ride.distanceM)} km', style: muted),
                  if (power != null) Text('$power W avg', style: muted),
                  if (cadence != null) Text('$cadence rpm', style: muted),
                ],
              ),
              if (!ride.saved)
                Text(
                  'Not saved: recording was interrupted',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bars of average power, each in the color of its zone when the FTP is known.
class _PowerGraph extends CustomPainter {
  _PowerGraph(this.ride, this.ftp, this.plain);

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
  bool shouldRepaint(_PowerGraph old) =>
      old.ride != ride || old.ftp != ftp || old.plain != plain;
}
