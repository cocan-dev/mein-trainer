/// Choosing whose rules a race is ridden by.
library;

import 'package:material_ui/material_ui.dart';

import '../routes/race.dart';
import '../routes/route_ride.dart';
import 'format.dart';

/// Asks for the rules of a race on [route]. Null when the rider only looked.
Future<RaceRules?> showRaceRules(BuildContext context, NamedRoute route) =>
    showModalBottomSheet<RaceRules>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RaceSheet(route),
    );

class _RaceSheet extends StatefulWidget {
  const _RaceSheet(this.route);

  final NamedRoute route;

  @override
  State<_RaceSheet> createState() => _RaceSheetState();
}

class _RaceSheetState extends State<_RaceSheet> {
  RaceRules _rules = RaceRules.half;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quiet = colors.onSurfaceVariant;
    final track = widget.route.track;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Race on ${widget.route.name}',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${(track.length / 1000).toStringAsFixed(1)} km · '
              '23 other riders · whose rules?',
              style: theme.textTheme.bodyLarge?.copyWith(color: quiet),
            ),
            const SizedBox(height: 8),
            for (final rules in RaceRules.values)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  selected: rules == _rules,
                  child: Material(
                    color: rules == _rules
                        ? const Color(0xff16322f)
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        width: 1.5,
                        color: rules == _rules
                            ? colors.primary
                            : colors.primaryContainer,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      title: Text(rules.title),
                      subtitle: Text(
                        'Drafting costs ${formatLength(rules.penalty)}',
                        style: TextStyle(color: quiet),
                      ),
                      trailing: rules == _rules
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      onTap: () => setState(() => _rules = rules),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Within ${Race.zone.round()} m of the rider in front you are '
              'drafting, and have ${Race.passTime.round()} seconds to pass.',
              style: theme.textTheme.bodyMedium?.copyWith(color: quiet),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                textStyle: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () => Navigator.pop(context, _rules),
              icon: const Icon(Icons.flag, size: 26),
              label: const Text('Start race'),
            ),
          ],
        ),
      ),
    );
  }
}
