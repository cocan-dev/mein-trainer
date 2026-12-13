import 'package:material_ui/material_ui.dart';

import '../routes/famous_climbs.dart';
import '../routes/route_ride.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import 'effort.dart';
import 'rider_art.dart';

/// The Routes tab: the climbs to ride, and who rides them.
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({
    super.key,
    required this.settings,
    required this.onStart,
  });

  final SettingsStore settings;
  final void Function(NamedRoute) onStart;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  RiderChoice _choice = const RiderChoice();
  List<NamedRoute> _climbs = const [];

  @override
  void initState() {
    super.initState();
    _load();
    _loadClimbs();
  }

  Future<void> _loadClimbs() async {
    try {
      final climbs = await loadFamousClimbs();
      if (mounted) setState(() => _climbs = climbs);
    } catch (error) {
      debugPrint('Reading the climbs failed: $error');
    }
  }

  Future<void> _load() async {
    try {
      final choice = await widget.settings.readRider();
      if (mounted && choice != null) setState(() => _choice = choice);
    } catch (error) {
      debugPrint('Reading the rider failed: $error');
    }
  }

  Future<void> _choose(RiderChoice choice) async {
    setState(() => _choice = choice);
    try {
      await widget.settings.writeRider(choice);
    } catch (error) {
      debugPrint('Saving the rider failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final route = practiceClimb;
    final track = route.track;
    return Scaffold(
      appBar: AppBar(title: const Text('Routes')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_climbs.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                      child: Text(
                        'Famous climbs',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    _steepness(theme),
                    for (final climb in _climbs) _climb(theme, climb),
                  ],
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(route.name, style: theme.textTheme.titleLarge),
                  Text(
                    '${(track.length / 1000).toStringAsFixed(1)} km, '
                    '${track.ascentLeft(0).round()} m of climbing. '
                    'A made-up mountain with hairpins.',
                  ),
                  SizedBox(
                    height: 72,
                    child: CustomPaint(painter: _Outline(route)),
                  ),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: () => widget.onStart(route),
                      child: const Text('Ride it'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text('Your rider', style: theme.textTheme.titleLarge),
                  for (final (title, woman) in const [
                    ('Women', true),
                    ('Men', false),
                  ]) ...[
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
                      _jersey(theme, null, 'Own jersey'),
                      for (final (i, color) in jerseyColors.indexed)
                        _jersey(theme, color, _jerseyNames[i]),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Riding your own GPX files comes next.'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Text(
              'Roads © OpenStreetMap contributors. Heights from Copernicus.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _aboutRoutes,
              child: const Text('About the route data'),
            ),
          ),
        ],
      ),
    );
  }

  /// What the colours of the little profiles mean.
  Widget _steepness(ThemeData theme) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Steepness', style: theme.textTheme.bodySmall),
        for (final (grade, name) in const [
          (0.0, 'under 6 %'),
          (6.0, '6–9'),
          (9.0, '9–11'),
          (11.0, '11 % or more'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              ColoredBox(
                color: gradeColor(grade),
                child: const SizedBox.square(dimension: 9),
              ),
              Text(name, style: theme.textTheme.bodySmall),
            ],
          ),
      ],
    ),
  );

  /// One climb to tap and ride.
  Widget _climb(ThemeData theme, NamedRoute climb) {
    final track = climb.track;
    final rise = track.elevation(track.length) - track.elevation(0);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => widget.onStart(climb),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 64,
                height: 36,
                child: CustomPaint(painter: _Outline(climb)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(climb.name, style: theme.textTheme.titleMedium),
                    Text(
                      '${climb.country} · '
                      '${(track.length / 1000).toStringAsFixed(1)} km · '
                      '${(rise / track.length * 100).toStringAsFixed(1)} % · '
                      '${track.ascentLeft(0).round()} m up',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.play_arrow),
            ],
          ),
        ),
      ),
    );
  }

  /// The credits the route data's licences ask for.
  void _aboutRoutes() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('About the route data'),
      content: const SingleChildScrollView(child: SelectableText(_routeData)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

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

  static const _jerseyNames = [
    'Green jersey',
    'Red jersey',
    'Blue jersey',
    'Orange jersey',
    'Pink jersey',
    'Purple jersey',
  ];

  Widget _jersey(ThemeData theme, int? color, String name) {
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

const _routeData =
    'Roads: © OpenStreetMap contributors, openstreetmap.org/copyright. The '
    'route files are made available under the Open Database License (ODbL).\n\n'
    'Heights: produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and '
    '© Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by '
    'the European Union and ESA; all rights reserved.\n\n'
    'The organisations in charge of the Copernicus programme by law or by '
    'delegation do not incur any liability for any use of the Copernicus '
    'WorldDEM-30.';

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

/// The route from the side, small.
class _Outline extends CustomPainter {
  _Outline(this.route);

  final NamedRoute route;

  @override
  void paint(Canvas canvas, Size size) {
    final track = route.track;
    final low = track.lowest;
    final rise = track.highest - low;
    double y(double s) =>
        size.height - (track.elevation(s) - low) / rise * (size.height - 4);
    const parts = 56;
    final piece = track.length / parts;
    for (var i = 0; i < parts; i++) {
      final from = i * piece, to = from + piece;
      final left = i * size.width / parts;
      final right = (i + 1) * size.width / parts + 0.5;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(left, size.height),
          Offset(left, y(from)),
          Offset(right, y(to)),
          Offset(right, size.height),
        ], true),
        Paint()
          ..color = gradeColor(
            (track.elevation(to) - track.elevation(from)) / piece * 100,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Outline old) => old.route != route;
}
