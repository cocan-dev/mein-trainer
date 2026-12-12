import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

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
  });

  final ValueListenable<int?> power;

  /// Decides the zone; steadier than [power].
  final ValueListenable<int?> averagePower;
  final ValueListenable<int?> ftp;
  final VoidCallback onSetFtp;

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
              Text(
                zone == null
                    ? 'Power · W'
                    : 'Zone ${zone.number} · ${zone.name}',
                style: theme.textTheme.titleMedium,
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
