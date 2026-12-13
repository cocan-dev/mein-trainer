import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../routes/famous_routes.dart';
import '../routes/own_routes.dart';
import '../routes/pick_gpx.dart';
import '../routes/route_ride.dart';
import '../routes/route_store.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import 'effort.dart';
import 'rider_picker.dart';

/// The Routes tab: who rides, the rider's own routes and the famous ones.
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({
    super.key,
    required this.settings,
    required this.routes,
    required this.pickRoute,
    required this.now,
    required this.visible,
    required this.onStart,
  });

  final SettingsStore settings;
  final RouteStore routes;
  final PickRoute pickRoute;
  final DateTime Function() now;

  /// Whether the tab is the one on screen.
  final bool visible;
  final void Function(NamedRoute) onStart;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  RiderChoice _choice = const RiderChoice();
  List<NamedRoute> _own = const [];
  List<FamousRoute> _famous = const [];
  bool _askedFamous = false;

  @override
  void initState() {
    super.initState();
    _loadRider();
    _loadOwn();
    _loadFamousWhenSeen();
  }

  @override
  void didUpdateWidget(RoutesScreen old) {
    super.didUpdateWidget(old);
    _loadFamousWhenSeen();
  }

  /// Reading the famous routes takes a moment: not while the app is starting.
  void _loadFamousWhenSeen() {
    if (!widget.visible || _askedFamous) return;
    _askedFamous = true;
    _loadFamous();
  }

  Future<void> _loadRider() async {
    try {
      final choice = await widget.settings.readRider();
      if (mounted && choice != null) setState(() => _choice = choice);
    } catch (error) {
      debugPrint('Reading the rider failed: $error');
    }
  }

  Future<void> _loadOwn() async {
    try {
      final routes = <NamedRoute>[];
      for (final stored in await widget.routes.list()) {
        try {
          routes.add(ownRoute(stored));
        } on FormatException catch (error) {
          debugPrint('Reading ${stored.name} failed: $error');
        }
      }
      if (mounted) setState(() => _own = routes);
    } catch (error) {
      debugPrint('Reading your routes failed: $error');
    }
  }

  Future<void> _loadFamous() async {
    try {
      final routes = await loadFamousRoutes();
      if (mounted) setState(() => _famous = routes);
    } catch (error) {
      debugPrint('Reading the famous routes failed: $error');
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

  Future<void> _add() async {
    String news;
    try {
      final picked = await widget.pickRoute();
      if (picked == null) return;
      final route = await addRoute(
        widget.routes,
        picked.name,
        picked.bytes,
        widget.now(),
      );
      if (mounted) setState(() => _own = [route, ..._own]);
      news = 'Added ${route.name}';
    } on FormatException catch (error) {
      news = error.message;
    } catch (error) {
      debugPrint('Adding a route failed: $error');
      news = 'Could not add that file.';
    }
    _say(news);
  }

  Future<void> _delete(NamedRoute route) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${route.name}?'),
        content: const Text('The file you added it from stays where it is.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.routes.delete(route.id);
      if (mounted) {
        setState(() => _own = [..._own.where((r) => r.id != route.id)]);
      }
    } catch (error) {
      debugPrint('Deleting a route failed: $error');
      _say('Could not delete it.');
    }
  }

  void _say(String news) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(news)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Routes')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          RiderRow(choice: _choice, onChoose: _choose),
          _card(theme, 'Your routes', [
            if (_own.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  'Add a GPX file from your bike computer, Strava or a race '
                  'website, and ride it here.',
                ),
              ),
            for (final route in _own) _ownRow(theme, route),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: OutlinedButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: const Text('Add a GPX file'),
              ),
            ),
          ]),
          if (_famous.isNotEmpty)
            _card(theme, 'Famous routes', [
              _steepness(theme),
              for (final (level, name, means) in const [
                (RouteLevel.easy, 'Easy', 'flat or downhill'),
                (RouteLevel.medium, 'Medium', 'flat with some climbing'),
                (RouteLevel.hard, 'Hard', 'long climbs'),
              ]) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
                  child: Text(
                    '$name · $means',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                for (final famous in _famous)
                  if (famous.level == level) _famousRow(theme, famous),
              ],
            ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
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

  Widget _card(ThemeData theme, String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: Text(title, style: theme.textTheme.titleLarge),
          ),
          ...children,
        ],
      ),
    ),
  );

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

  Widget _famousRow(ThemeData theme, FamousRoute famous) {
    final route = famous.route;
    if (route == null) {
      return _row(
        theme,
        name: famous.name,
        about: '${famous.place} · about ${famous.about} km · coming soon',
      );
    }
    return _row(
      theme,
      route: route,
      name: route.name,
      about: '${famous.place} · ${_size(route)}',
      end: const Icon(Icons.play_arrow),
    );
  }

  Widget _ownRow(ThemeData theme, NamedRoute route) {
    final level = switch (route.level) {
      RouteLevel.easy => 'Easy',
      RouteLevel.medium => 'Medium',
      _ => 'Hard',
    };
    return _row(
      theme,
      route: route,
      name: route.name,
      about: '$level · ${_size(route)}',
      end: IconButton(
        tooltip: 'Delete ${route.name}',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(route),
      ),
    );
  }

  String _size(NamedRoute route) =>
      '${(route.track.length / 1000).toStringAsFixed(1)} km · '
      '${route.track.ascentLeft(0).round()} m up';

  /// One route to tap and ride; without a [route] it can only be seen.
  Widget _row(
    ThemeData theme, {
    NamedRoute? route,
    required String name,
    required String about,
    Widget? end,
  }) {
    final faded = route == null ? theme.disabledColor : null;
    return Semantics(
      button: route != null,
      child: InkWell(
        onTap: route == null ? null : () => widget.onStart(route),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 64,
                height: 36,
                child: route == null
                    ? null
                    : CustomPaint(painter: _Outline(route)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: faded,
                      ),
                    ),
                    Text(
                      about,
                      style: theme.textTheme.bodySmall?.copyWith(color: faded),
                    ),
                  ],
                ),
              ),
              SizedBox.square(dimension: 40, child: Center(child: end)),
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
}

const _routeData =
    'Roads: © OpenStreetMap contributors, openstreetmap.org/copyright. The '
    'route files are made available under the Open Database License (ODbL).\n\n'
    'Heights: produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and '
    '© Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by '
    'the European Union and ESA; all rights reserved.\n\n'
    'The organisations in charge of the Copernicus programme by law or by '
    'delegation do not incur any liability for any use of the Copernicus '
    'WorldDEM-30.\n\n'
    'Weather: Weather data by Open-Meteo.com (open-meteo.com), under CC BY 4.0 '
    '(creativecommons.org/licenses/by/4.0). To get it, the app sends where the '
    'route starts, rounded to about 10 km. The wind the trainer feels is worked '
    'out from it.';

/// The route from the side, small.
class _Outline extends CustomPainter {
  _Outline(this.route);

  final NamedRoute route;

  @override
  void paint(Canvas canvas, Size size) {
    final track = route.track;
    final low = track.lowest;
    // Small differences in height must not look like mountains.
    final rise = max(200.0, track.highest - low);
    double y(double s) =>
        size.height - 5 - (track.elevation(s) - low) / rise * (size.height - 7);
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
