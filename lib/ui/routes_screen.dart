import 'package:material_ui/material_ui.dart';

import '../drawing/drawn_route.dart';
import '../routes/famous_routes.dart';
import '../routes/own_routes.dart';
import '../routes/pick_gpx.dart';
import '../routes/route_ride.dart';
import '../routes/route_store.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import 'draw_route_screen.dart';
import 'effort.dart';
import 'rider_picker.dart';
import 'route_map.dart';
import 'route_profile.dart';
import 'route_sheet.dart';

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
    this.drawing,
  });

  final SettingsStore settings;
  final RouteStore routes;
  final PickRoute pickRoute;
  final DateTime Function() now;

  /// Whether the tab is the one on screen.
  final bool visible;
  final void Function(NamedRoute) onStart;

  /// Without it, routes cannot be drawn.
  final Drawing? drawing;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  RiderChoice _choice = const RiderChoice();
  List<NamedRoute> _own = const [];

  /// The ids of the routes that were drawn here, and so can be changed.
  Set<String> _drawn = const {};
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
      final drawn = <String>{};
      for (final stored in await widget.routes.list()) {
        try {
          routes.add(ownRoute(stored));
          if (drawnPoints(stored.gpx) != null) drawn.add(stored.id);
        } on FormatException catch (error) {
          debugPrint('Reading ${stored.name} failed: $error');
        }
      }
      if (mounted) {
        setState(() {
          _own = routes;
          _drawn = drawn;
        });
      }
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

  /// Draws a new route, or changes [route].
  Future<void> _draw([NamedRoute? route]) async {
    try {
      final editing = route == null
          ? null
          : (await widget.routes.list()).firstWhere((s) => s.id == route.id);
      if (!mounted) return;
      final near = _own.isEmpty ? null : _own.first.track.place;
      final saved = await Navigator.push<NamedRoute>(
        context,
        MaterialPageRoute(
          builder: (context) => DrawRouteScreen(
            drawing: widget.drawing!,
            store: widget.routes,
            now: widget.now,
            editing: editing,
            near: near,
          ),
        ),
      );
      if (saved == null) return;
      await _loadOwn();
      _say('Saved ${saved.name}');
    } catch (error) {
      debugPrint('Drawing a route failed: $error');
      _say('Could not open that route.');
    }
  }

  Future<void> _delete(NamedRoute route) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${route.name}?'),
        content: Text(
          _drawn.contains(route.id)
              ? 'It cannot be brought back.'
              : 'The file you added it from stays where it is.',
        ),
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  widget.drawing == null
                      ? 'Add a GPX file from your bike computer, Strava or a '
                            'race website, and ride it here.'
                      : 'Draw a route on a map, or add a GPX file from your '
                            'bike computer, Strava or a race website.',
                ),
              ),
            for (final route in _own) _ownRow(theme, route),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 6,
                children: [
                  if (widget.drawing != null)
                    FilledButton.tonalIcon(
                      onPressed: _draw,
                      icon: const Icon(Icons.edit_location_alt_outlined),
                      label: const Text('Draw a route'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add a GPX file'),
                  ),
                ],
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
      sheet: '${famous.place} · ${_level(famous.level)}',
    );
  }

  String _level(RouteLevel? level) => switch (level) {
    RouteLevel.easy => 'Easy',
    RouteLevel.medium => 'Medium',
    _ => 'Hard',
  };

  Widget _ownRow(ThemeData theme, NamedRoute route) {
    final level = _level(route.level);
    return _row(
      theme,
      route: route,
      own: true,
      name: route.name,
      about: '$level · ${_size(route)}',
      sheet: level,
    );
  }

  /// Shows the route first: a stray touch must not start a ride.
  Future<void> _open(NamedRoute route, String about, bool own) async {
    final choice = await showRoute(
      context,
      route: route,
      about: about,
      settings: widget.settings,
      own: own,
      drawn: widget.drawing != null && _drawn.contains(route.id),
    );
    if (!mounted) return;
    switch (choice) {
      case RouteChoice.ride:
        widget.onStart(route);
      case RouteChoice.change:
        await _draw(route);
      case RouteChoice.delete:
        await _delete(route);
      case null:
    }
  }

  String _size(NamedRoute route) =>
      '${(route.track.length / 1000).toStringAsFixed(1)} km · '
      '${route.track.ascentLeft(0).round()} m up';

  /// One route to tap and ride; without a [route] it can only be seen.
  Widget _row(
    ThemeData theme, {
    NamedRoute? route,
    bool own = false,
    required String name,
    required String about,
    String sheet = '',
  }) {
    final faded = route == null ? theme.disabledColor : null;
    return Semantics(
      button: route != null,
      child: InkWell(
        onTap: route == null ? null : () => _open(route, sheet, own),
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
                    : CustomPaint(painter: RouteProfile(route.track)),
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
              SizedBox.square(
                dimension: 40,
                child: route == null ? null : const Icon(Icons.chevron_right),
              ),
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
    'out from it.\n\n'
    'Drawing a route: the map is from OpenFreeMap (openfreemap.org), © '
    'OpenMapTiles, data from OpenStreetMap. Roads are found by the routing '
    'server of FOSSGIS (routing.openstreetmap.de), which gets the points you '
    'tap and keeps them in its logs; report map mistakes at '
    'openstreetmap.org/fixthemap. Heights and town search are from '
    'Open-Meteo.com, with Copernicus GLO-90 heights and GeoNames places.';
