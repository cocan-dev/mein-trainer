/// A route up close, before riding it.
library;

import 'package:material_ui/material_ui.dart';

import '../routes/route_ride.dart';
import '../routes/route_track.dart';
import '../settings/settings_store.dart';
import 'format.dart';
import 'route_profile.dart';

/// What the rider chose to do with the route they looked at.
enum RouteChoice { ride, race, change, delete }

/// Shows [route] with its hills and figures. Null when the rider only looked.
Future<RouteChoice?> showRoute(
  BuildContext context, {
  required NamedRoute route,
  required String about,
  required SettingsStore settings,
  bool own = false,
  bool drawn = false,
}) => showModalBottomSheet<RouteChoice>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _RouteSheet(route, about, settings, own, drawn),
);

/// How long [track] takes a rider who holds an easy pace for them.
Duration rideTime(RouteTrack track, {int? ftp, double? weightKg}) {
  final watts = ftp == null ? 130.0 : ftp * 0.7;
  final mass = (weightKg ?? 75) + 9;
  var seconds = 0.0;
  const piece = 100.0;
  for (var at = 0.0; at < track.length; at += piece) {
    final length = at + piece > track.length ? track.length - at : piece;
    seconds += length / speedFor(watts, track.grade(at), mass);
  }
  return Duration(seconds: seconds.round());
}

class _RouteSheet extends StatefulWidget {
  const _RouteSheet(
    this.route,
    this.about,
    this.settings,
    this.own,
    this.drawn,
  );

  final NamedRoute route;
  final String about;
  final SettingsStore settings;
  final bool own;
  final bool drawn;

  @override
  State<_RouteSheet> createState() => _RouteSheetState();
}

class _RouteSheetState extends State<_RouteSheet> {
  Duration? _time;

  @override
  void initState() {
    super.initState();
    _estimate();
  }

  Future<void> _estimate() async {
    int? ftp;
    double? weight;
    try {
      ftp = await widget.settings.readFtp();
      weight = (await widget.settings.readProfile()).weightKg;
    } catch (error) {
      debugPrint('Reading the rider settings failed: $error');
    }
    if (!mounted) return;
    var time = rideTime(widget.route.track, ftp: ftp, weightKg: weight);
    // A guess should not look more exact than it is.
    final step = time.inMinutes < 30 ? 1 : 5;
    time = Duration(minutes: (time.inSeconds / 60 / step).round() * step);
    setState(() => _time = time);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final track = widget.route.track;
    Widget fact(String value, String name) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(name, style: theme.textTheme.bodyMedium?.copyWith(color: quiet)),
        ],
      ),
    );
    void choose(RouteChoice choice) => Navigator.pop(context, choice);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.route.name,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.about,
              style: theme.textTheme.bodyLarge?.copyWith(color: quiet),
            ),
            const SizedBox(height: 20),
            Text(
              'Highest point ${track.highest.round()} m',
              style: theme.textTheme.bodySmall?.copyWith(color: quiet),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 130,
              child: CustomPaint(painter: RouteProfile(track, parts: 120)),
            ),
            const SizedBox(height: 4),
            DefaultTextStyle.merge(
              style: theme.textTheme.bodySmall?.copyWith(color: quiet),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Text('Start'), Text('Finish')],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              spacing: 16,
              children: [
                fact(
                  '${(track.length / 1000).toStringAsFixed(1)} km',
                  'distance',
                ),
                fact('${track.ascentLeft(0).round()} m', 'of climbing'),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              _time == null ? '' : 'About ${formatLength(_time!)} for you',
              style: theme.textTheme.bodyLarge?.copyWith(color: quiet),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                textStyle: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () => choose(RouteChoice.ride),
              icon: const Icon(Icons.play_arrow, size: 28),
              label: const Text('Start ride'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                textStyle: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () => choose(RouteChoice.race),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Race'),
            ),
            if (widget.own) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (widget.drawn)
                    TextButton.icon(
                      onPressed: () => choose(RouteChoice.change),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Change route'),
                    ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xffff9a9a),
                    ),
                    onPressed: () => choose(RouteChoice.delete),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete route'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
