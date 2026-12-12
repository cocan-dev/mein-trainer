import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import 'effort.dart';
import 'live_text.dart';

/// The big power number, on the color of the current effort zone.
class PowerPanel extends StatelessWidget {
  const PowerPanel({
    super.key,
    required this.power,
    required this.averagePower,
    required this.ftp,
    required this.onSetFtp,
    required this.heartRate,
  });

  final ValueListenable<int?> power;

  /// Decides the zone; steadier than [power].
  final ValueListenable<int?> averagePower;
  final ValueListenable<int?> ftp;
  final VoidCallback onSetFtp;
  final HeartRateMonitor heartRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([averagePower, ftp]),
      // The number itself is not rebuilt when only the zone changes.
      child: FittedBox(
        child: RepaintBoundary(
          child: LiveText<int?>(
            power,
            (watts) => watts?.toString() ?? '–',
            style: theme.textTheme.displayLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      builder: (context, number) {
        final limit = ftp.value;
        final watts = averagePower.value;
        final zone = limit == null || watts == null
            ? null
            : powerZone(watts, limit);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          decoration: BoxDecoration(
            color: zone?.back ?? theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              _Header(
                title: zone == null
                    ? 'Power · W'
                    : 'Zone ${zone.number} · ${zone.name}',
                heartRate: heartRate,
              ),
              Expanded(child: number!),
              if (zone != null)
                Text('watts', style: theme.textTheme.bodyMedium),
              if (limit == null)
                TextButton(
                  onPressed: onSetFtp,
                  child: const Text('Set your FTP for effort colors'),
                )
              else
                Semantics(
                  button: true,
                  label: 'Change FTP, now $limit watts',
                  child: InkWell(
                    onTap: onSetFtp,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: _ZoneBar(current: zone?.number),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The zone, and the heart rate beside it when there is a strap.
class _Header extends StatelessWidget {
  const _Header({required this.title, required this.heartRate});

  final String title;
  final HeartRateMonitor heartRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium,
    );
    return ValueListenableBuilder(
      valueListenable: heartRate.strap,
      builder: (context, strap, _) {
        if (strap == null) return text;
        return Row(
          spacing: 8,
          children: [
            Expanded(child: text),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(
                      Icons.favorite,
                      size: 22,
                      color: theme.colorScheme.onErrorContainer,
                      semanticLabel: 'Heart rate',
                    ),
                    ValueListenableBuilder(
                      valueListenable: heartRate.bpm,
                      builder: (context, bpm, _) => Text(
                        bpm?.toString() ?? '–',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ZoneBar extends StatelessWidget {
  const _ZoneBar({required this.current});

  final int? current;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: Row(
        spacing: 4,
        children: [
          for (final zone in powerZones)
            Expanded(
              child: Container(
                height: zone.number == current ? 14 : 6,
                decoration: BoxDecoration(
                  color: zone.number == current
                      ? zone.color
                      : zone.color.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
