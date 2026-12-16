/// Drawing a route: tap points on a map, the road between them is found, and
/// what was drawn is kept as a route to ride.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../drawing/drawn_route.dart';
import '../drawing/place_search.dart';
import '../drawing/road_finder.dart';
import '../drawing/route_draft.dart';
import '../routes/own_routes.dart';
import '../routes/route_store.dart';
import 'over_map.dart';
import 'route_map.dart';
import 'route_profile.dart';

/// The middle of Europe from far off, when there is nowhere better to begin.
const Place _europe = (lat: 48.5, lon: 10.0);

/// Pops with the route it saved, or with nothing.
class DrawRouteScreen extends StatefulWidget {
  const DrawRouteScreen({
    super.key,
    required this.drawing,
    required this.store,
    required this.now,
    this.editing,
    this.near,
  });

  final Drawing drawing;
  final RouteStore store;
  final DateTime Function() now;

  /// A route drawn before, to change.
  final StoredRoute? editing;

  /// Where to begin looking when there is nothing to change.
  final Place? near;

  @override
  State<DrawRouteScreen> createState() => _DrawRouteScreenState();
}

class _DrawRouteScreenState extends State<DrawRouteScreen> {
  late final List<Place> _before =
      drawnPoints(widget.editing?.gpx ?? '') ?? const [];
  late final _draft = RouteDraft(
    roads: widget.drawing.roads,
    heights: widget.drawing.heights,
    points: _before,
  );
  late final _aim = ValueNotifier(
    _before.isNotEmpty
        ? MapAim(_before)
        : widget.near == null
        ? MapAim([_europe], zoom: 3.5)
        : MapAim([widget.near!], zoom: 11),
  );

  /// The point tapped, to delete it.
  int? _selected;
  bool _saving = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_changed);
  }

  @override
  void dispose() {
    _draft.dispose();
    _aim.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {
      if ((_selected ?? 0) >= _draft.points.length) _selected = null;
    });
  }

  /// Puts the tapped point down and makes a change.
  void _do(VoidCallback change) {
    setState(() => _selected = null);
    change();
  }

  void _tap(Place place) {
    if (_selected != null) {
      setState(() => _selected = null);
      return;
    }
    if (_draft.points.isNotEmpty && _draft.points.last == place) return;
    _draft.add(place);
  }

  Future<void> _search() async {
    final found = await showDialog<NamedPlace>(
      context: context,
      builder: (context) =>
          OverMap(child: _SearchDialog(widget.drawing.search)),
    );
    if (found != null) _aim.value = MapAim([found.place]);
  }

  Future<void> _save() async {
    final points = _draft.points, line = _draft.line;
    if (line == null) return;
    final editing = widget.editing;
    final now = widget.now();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => OverMap(
        child: _NameDialog(
          editing?.name ?? 'My route ${now.day}.${now.month}.${now.year}',
        ),
      ),
    );
    if (name == null || !mounted) return;
    setState(() => _saving = true);
    // A changed road starts afresh: best times on the old one do not count.
    final id = editing != null && !_draft.canUndo
        ? editing.id
        : 'own-${now.millisecondsSinceEpoch}';
    final stored = (id: id, name: name, gpx: drawnGpx(name, points, line));
    try {
      final route = ownRoute(stored);
      await widget.store.add(stored);
      if (editing != null && editing.id != id) {
        await widget.store.delete(editing.id);
      }
      if (!mounted) return;
      setState(() => _leaving = true);
      Navigator.pop(context, route);
    } on FormatException catch (error) {
      _say(error.message);
    } catch (error) {
      debugPrint('Saving the route failed: $error');
      _say('Could not save it.');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _askToLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => OverMap(
        child: AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text('What you changed here will be lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Stay'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      ),
    );
    if (leave != true || !mounted) return;
    setState(() => _leaving = true);
    Navigator.pop(context);
  }

  void _say(String news) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(news)));
  }

  @override
  Widget build(BuildContext context) {
    final map = _map(context);
    return PopScope(
      canPop: _leaving || !_draft.canUndo,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _askToLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.editing == null ? 'Draw a route' : 'Change a route',
          ),
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            // Until there is something to work on, the map has it all. The
            // map keeps its place in the tree, or it would load again.
            builder: (context, box) => Flex(
              direction: box.maxWidth > box.maxHeight
                  ? Axis.horizontal
                  : Axis.vertical,
              children: [
                Expanded(child: map),
                if (_started)
                  box.maxWidth > box.maxHeight
                      ? SizedBox(
                          width: 360,
                          child: SingleChildScrollView(child: _sheet(context)),
                        )
                      : _sheet(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Whether there is a point, or one to bring back.
  bool get _started =>
      _draft.points.isNotEmpty || _draft.canUndo || _draft.problem != null;

  Widget _map(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: widget.drawing.map(
            RouteMapView(
              points: _draft.points,
              legs: _draft.legs,
              selected: _selected,
              aim: _aim,
              onTap: _tap,
              onTapPoint: (i) => setState(() => _selected = i),
              onMovePoint: (i, to) => _do(() => _draft.move(i, to)),
              onLeg: (leg, at) => _do(() => _draft.insert(leg, at)),
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          top: 10,
          child: OverMap(
            child: Material(
              color: theme.colorScheme.surface,
              shape: const StadiumBorder(),
              elevation: 3,
              child: ListTile(
                dense: true,
                shape: const StadiumBorder(),
                leading: const Icon(Icons.search),
                title: const Text('Search for a town'),
                onTap: _search,
              ),
            ),
          ),
        ),
        if (!_started)
          Positioned(
            left: 24,
            right: 24,
            bottom: 40,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: theme.colorScheme.surface,
                  shape: const StadiumBorder(),
                  elevation: 6,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 16,
                    ),
                    child: Text(
                      'Touch where your ride starts',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // In a browser MapLibre spells its own credit out; on a phone it
        // folds it away behind a button, so it is written here as well.
        if (!kIsWeb)
          const Positioned(
            right: 4,
            bottom: 4,
            child: IgnorePointer(
              child: ColoredBox(
                color: Color(0xccffffff),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  child: Text(
                    '© OpenStreetMap · OpenMapTiles · OpenFreeMap',
                    style: TextStyle(fontSize: 10, color: Color(0xff222222)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sheet(BuildContext context) {
    final theme = Theme.of(context);
    final track = _draft.track;
    final points = _draft.points.length;
    final drawn = points > 1;
    final unfinished = drawn && !_draft.busy && track == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 20,
            children: [
              _figure(theme, (_draft.length / 1000).toStringAsFixed(1), 'km'),
              _figure(
                theme,
                track == null ? '–' : '${track.ascentLeft(0).round()}',
                'm up',
              ),
              const Spacer(),
              if (_draft.busy)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          SizedBox(
            height: 64,
            child: _draft.problem != null
                ? Center(
                    child: Text(
                      _draft.problem!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  )
                : track != null
                ? CustomPaint(
                    size: const Size(double.infinity, 64),
                    painter: RouteProfile(track, parts: 90),
                  )
                : Center(
                    child: Text(switch (points) {
                      0 => 'Tap the map to set the start',
                      1 => 'Tap where to ride to',
                      _ => _draft.busy ? 'Finding the road…' : '',
                    }, style: theme.textTheme.bodyMedium),
                  ),
          ),
          SizedBox(height: 40, child: _tools(theme)),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlinedButton(
                  style: _tall,
                  onPressed: _draft.canUndo ? () => _do(_draft.undo) : null,
                  child: const Text('Undo'),
                ),
              ),
              Expanded(
                flex: 2,
                child: unfinished
                    ? FilledButton(
                        style: _tall,
                        onPressed: _draft.retry,
                        child: const Text('Try again'),
                      )
                    : FilledButton(
                        style: _tall,
                        onPressed: _draft.canSave && !_saving ? _save : null,
                        child: const Text('Save route'),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static final _tall = ButtonStyle(
    minimumSize: WidgetStateProperty.all(const Size.fromHeight(50)),
  );

  static final _small = ButtonStyle(
    padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 6)),
  );

  Widget _figure(ThemeData theme, String value, String unit) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        TextSpan(text: ' $unit', style: theme.textTheme.bodySmall),
      ],
    ),
  );

  /// What can be done with the tapped point, or else with the whole route.
  Widget _tools(ThemeData theme) {
    Widget button(String label, VoidCallback? onPressed, {Color? color}) =>
        Expanded(
          child: OutlinedButton(
            style: color == null
                ? _small
                : _small.copyWith(
                    foregroundColor: WidgetStateProperty.all(color),
                  ),
            onPressed: onPressed,
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
          ),
        );
    final selected = _selected;
    final points = _draft.points.length;
    return Row(
      spacing: 8,
      children: selected != null
          ? [
              Expanded(
                child: Text(
                  selected == 0 ? 'Start' : 'Point ${selected + 1}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              button(
                'Delete point',
                () => _do(() => _draft.delete(selected)),
                color: theme.colorScheme.error,
              ),
              button('Done', () => setState(() => _selected = null)),
            ]
          : [
              button(
                'Back to start',
                points < 2 || _draft.isLoop
                    ? null
                    : () => _do(_draft.backToStart),
              ),
              button(
                'Other way round',
                points < 2 ? null : () => _do(_draft.reverse),
              ),
              button('Clear all', points == 0 ? null : () => _do(_draft.clear)),
            ],
    );
  }
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog(this.search);

  final PlaceSearch search;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  final _name = TextEditingController();
  List<NamedPlace>? _found;
  String? _problem;
  bool _asking = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final name = _name.text.trim();
    if (name.length < 2 || _asking) return;
    setState(() {
      _asking = true;
      _problem = null;
    });
    try {
      final found = await widget.search(name);
      if (!mounted) return;
      setState(() {
        _found = found;
        if (found.isEmpty) _problem = 'Nothing found by that name.';
      });
    } catch (error) {
      debugPrint('Searching for a town failed: $error');
      if (mounted) {
        setState(() => _problem = 'Could not search. Is there internet?');
      }
    }
    if (mounted) setState(() => _asking = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Search for a town'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Name of a town',
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search),
                  onPressed: _ask,
                ),
              ),
              onSubmitted: (_) => _ask(),
            ),
            if (_asking) const LinearProgressIndicator(),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_problem!),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final place in _found ?? const <NamedPlace>[])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(place.name),
                      subtitle: Text(place.about),
                      onTap: () => Navigator.pop(context, place),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.name);

  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(
    text: widget.name,
  )..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    // The name is the first line of the file it is kept in.
    final name = _name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Name your route'),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Save')),
    ],
  );
}
