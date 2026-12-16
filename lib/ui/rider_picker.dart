import 'package:material_ui/material_ui.dart';

import '../settings/rider_choice.dart';
import '../settings/rider_profile.dart';
import 'rider_art.dart';

/// Who rides the routes: a row that shows the choice, and opens the picker.
class RiderRow extends StatelessWidget {
  const RiderRow({
    super.key,
    required this.choice,
    required this.onChoose,
    this.sex,
  });

  /// Only riders of this sex are offered, or all of them when it is not known.
  final Sex? sex;
  final RiderChoice choice;
  final void Function(RiderChoice) onChoose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final look = riderLook(choice.look);
    final jersey = choice.jersey == null
        ? 'own jersey'
        : _jerseyNames[jerseyColors.indexOf(choice.jersey!)].toLowerCase();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => _RiderSheet(choice, sex, onChoose),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 40,
                height: 60,
                child: CustomPaint(
                  painter: _Portrait(look, choice.jersey ?? look.jersey),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Your rider', style: theme.textTheme.titleMedium),
                    Text(
                      '${look.name}, ${look.woman ? 'woman' : 'man'} · $jersey',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                'Change',
                style: TextStyle(color: theme.colorScheme.primary),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Four women, four men or both, and the colour of the jersey.
class _RiderSheet extends StatefulWidget {
  const _RiderSheet(this.choice, this.sex, this.onChoose);

  final Sex? sex;
  final RiderChoice choice;
  final void Function(RiderChoice) onChoose;

  @override
  State<_RiderSheet> createState() => _RiderSheetState();
}

class _RiderSheetState extends State<_RiderSheet> {
  late RiderChoice _choice = widget.choice;

  void _choose(RiderChoice choice) {
    setState(() => _choice = choice);
    widget.onChoose(choice);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text('Your rider', style: theme.textTheme.titleLarge),
            for (final (title, woman) in [
              if (widget.sex != Sex.male) ('Women', true),
              if (widget.sex != Sex.female) ('Men', false),
            ]) ...[
              if (widget.sex == null)
                Text(title, style: theme.textTheme.bodySmall),
              Row(
                spacing: 8,
                children: [
                  for (final look in riderLooks)
                    if (look.woman == woman)
                      Expanded(child: _rider(theme, look)),
                ],
              ),
            ],
            Text('Jersey', style: theme.textTheme.bodySmall),
            Wrap(
              spacing: 4,
              children: [
                _jersey(null, 'Own jersey'),
                for (final (i, color) in jerseyColors.indexed)
                  _jersey(color, _jerseyNames[i]),
              ],
            ),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rider(ThemeData theme, RiderLook look) {
    final chosen = look.id == _choice.look;
    return Semantics(
      button: true,
      selected: chosen,
      label: '${look.woman ? 'Woman' : 'Man'}, ${look.name}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(look.id),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _choose(RiderChoice(look.id, _choice.jersey)),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: chosen ? theme.colorScheme.secondaryContainer : null,
            border: Border.all(
              width: 2,
              color: chosen ? theme.colorScheme.primary : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 92,
                width: double.infinity,
                child: CustomPaint(
                  painter: _Portrait(look, _choice.jersey ?? look.jersey),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(look.name, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _jersey(int? color, String name) {
    final chosen = color == _choice.jersey;
    return Semantics(
      button: true,
      selected: chosen,
      label: name,
      excludeSemantics: true,
      child: Tooltip(
        message: name,
        child: InkResponse(
          onTap: () => _choose(RiderChoice(_choice.look, color)),
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color == null ? null : Color(color),
                  gradient: color != null
                      ? null
                      : const SweepGradient(
                          colors: [
                            Color(0xff1d9e75),
                            Color(0xffd8362f),
                            Color(0xff7a4fd0),
                            Color(0xffe8dcc0),
                            Color(0xff1d9e75),
                          ],
                        ),
                  border: Border.all(
                    width: 3,
                    color: chosen ? Colors.white : Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The names of [jerseyColors], in their order.
const _jerseyNames = [
  'Green jersey',
  'Red jersey',
  'Blue jersey',
  'Orange jersey',
  'Pink jersey',
  'Purple jersey',
];

/// A rider seen from behind, as tall as there is room.
class _Portrait extends CustomPainter {
  _Portrait(this.look, this.jersey);

  final RiderLook look;
  final int jersey;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.height / riderBox.height;
    canvas
      ..save()
      ..translate(size.width / 2, 0)
      ..scale(k)
      ..translate(-riderFoot.dx, -riderBox.top);
    paintRider(canvas, look, Color(jersey), 0.1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Portrait old) => old.look != look || old.jersey != jersey;
}
