import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../weather/weather.dart';
import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import '../routes/route_ride.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_message.dart';
import 'rider_art.dart';
import '../workouts/workout.dart';
import 'format.dart';
import 'profile_card.dart';
import 'ride_library.dart';
import 'ride_screen.dart';
import 'route_ride_screen.dart';
import 'strap_card.dart';
import 'summary_screen.dart';

/// The Ride tab: finds the trainer and connects to it.
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.ble,
    required this.trainer,
    required this.heartRate,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
    this.weather,
    required this.library,
    required this.onOpenRide,
    required this.visible,
    required this.workout,
    required this.route,
    required this.onPlanOver,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final HeartRateMonitor heartRate;

  /// False while another tab is in front.
  final bool visible;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;
  final WeatherSource? weather;
  final RideLibrary library;
  final void Function(Ride) onOpenRide;

  /// To be done on the next ride, or null for riding freely.
  final Workout? workout;

  /// To be ridden next, or null.
  final NamedRoute? route;

  /// The workout or route was ridden, or the rider changed their mind.
  final VoidCallback onPlanOver;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const _scanTime = Duration(seconds: 20);

  final _found = <String, FoundDevice>{};
  StreamSubscription<FoundDevice>? _scan;
  Timer? _scanTimer;
  bool _scanning = false;
  String? _connectingTo;

  /// The trainer held ready for a ride, kept while it is looked for again.
  FoundDevice? _device;
  bool _riding = false;
  String? _problem;
  String? _details;

  /// Who the TV shows waiting on the road.
  TvHomeNow _tvRider = const TvHomeNow();

  /// The remembered trainer is connected to by itself once, when the app opens.
  /// Never again after that, or ending a ride would start the next one.
  bool _mayAutoConnect = true;

  @override
  void initState() {
    super.initState();
    widget.trainer.link.addListener(_onLink);
    widget.trainer.reconnecting.addListener(_onLink);
    _startScan();
  }

  Future<void> _readRider() async {
    try {
      final choice = await widget.settings.readRider();
      if (choice == null || !mounted) return;
      setState(
        () => _tvRider = TvHomeNow(
          rider: choice.look,
          jersey: choice.jersey ?? riderLook(choice.look).jersey,
        ),
      );
    } catch (error) {
      debugPrint('Reading the rider failed: $error');
    }
  }

  /// Keeps a TV's home screen in step with this one.
  void _tellTv(BuildContext context) {
    TvScope.of(context)?.home(
      TvHomeNow(
        trainer: _held && widget.trainer.link.value == LinkState.connected
            ? TvTrainer.connected
            : _found.isNotEmpty && !_held
            ? TvTrainer.found
            : TvTrainer.asleep,
        rider: _tvRider.rider,
        jersey: _tvRider.jersey,
      ),
    );
  }

  /// Whether a trainer is connected, or about to be again.
  bool get _held =>
      _device != null &&
      (widget.trainer.link.value == LinkState.connected ||
          widget.trainer.reconnecting.value);

  /// A trainer found again after a dropout starts what was waiting for it.
  void _onLink() {
    if (!mounted) return;
    setState(() {});
    if (_planned &&
        _connectingTo == null &&
        widget.visible &&
        widget.trainer.link.value == LinkState.connected &&
        _device != null &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      _ride();
    }
  }

  bool get _planned => widget.workout != null || widget.route != null;

  /// Picking a workout or a route asks to get going, so connect without another
  /// tap.
  @override
  void didUpdateWidget(ScanScreen old) {
    super.didUpdateWidget(old);
    if (!_planned ||
        (widget.workout == old.workout && widget.route == old.route)) {
      return;
    }
    if (_connectingTo != null) return;
    if (_held) {
      // Ready already; nothing can be opened in the middle of a build.
      if (widget.trainer.link.value == LinkState.connected) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _planned) _ride();
        });
      }
      return;
    }
    _mayAutoConnect = true;
    if (_found.length == 1) {
      _connect(_found.values.single);
    } else if (_found.isEmpty && !_scanning) {
      _startScan();
    }
  }

  @override
  void dispose() {
    widget.trainer.link.removeListener(_onLink);
    widget.trainer.reconnecting.removeListener(_onLink);
    _scanTimer?.cancel();
    _scan?.cancel();
    super.dispose();
  }

  Future<void> _startScan() async {
    unawaited(_readRider());
    await _stopScan();
    if (!mounted) return;
    setState(() {
      _found.clear();
      _problem = null;
      _details = null;
      _scanning = true;
    });
    try {
      await widget.ble.prepare();
      final remembered = await _remembered(DeviceRole.trainer);
      final strap = await _remembered(DeviceRole.strap);
      if (!mounted || !_scanning) return;
      // The strap has its own search, which carries on during a ride.
      if (strap != null) unawaited(widget.heartRate.use(strap));
      _scan = widget.ble.scanForTrainers().listen((device) {
        setState(() => _found[device.id] = device);
        // Not while something else is in front of this screen.
        if (mounted &&
            _mayAutoConnect &&
            (device.id == remembered?.id || (_planned && remembered == null)) &&
            widget.visible &&
            (ModalRoute.of(context)?.isCurrent ?? false)) {
          _connect(device);
        }
      }, onError: _scanFailed);
      _scanTimer = Timer(_scanTime, () async {
        await _stopScan();
        if (mounted) setState(() {});
      });
    } catch (error) {
      _scanFailed(error);
    }
  }

  void _scanFailed(Object error) {
    _stopScan();
    if (!mounted) return;
    setState(() {
      _problem = error is BleProblem
          ? error.message
          : 'Could not search. Turn Bluetooth off and on, then search again.';
      _details = error is BleProblem ? error.details : '$error';
    });
  }

  Future<void> _stopScan() async {
    _scanning = false;
    _scanTimer?.cancel();
    final scan = _scan;
    _scan = null;
    await scan?.cancel();
  }

  Future<FoundDevice?> _remembered(DeviceRole role) async {
    try {
      return await widget.settings.readDevice(role);
    } catch (error) {
      debugPrint('Reading the remembered device failed: $error');
      return null;
    }
  }

  Future<void> _remember(FoundDevice device) async {
    try {
      await widget.settings.writeDevice(DeviceRole.trainer, device);
    } catch (error) {
      debugPrint('Remembering the trainer failed: $error');
    }
  }

  Future<void> _connect(FoundDevice device) async {
    _mayAutoConnect = false;
    await _stopScan();
    if (!mounted) return;
    setState(() {
      _connectingTo = device.id;
      _problem = null;
      _details = null;
    });
    await widget.trainer.connect(device.id);
    if (!mounted) return;
    if (widget.trainer.link.value != LinkState.connected) {
      _connectingTo = null;
      setState(() {
        _problem = widget.trainer.problem.value;
        _details = widget.trainer.problemDetails;
      });
      return;
    }
    setState(() {
      _connectingTo = null;
      _device = device;
    });
    await _remember(device);
    // A free ride waits to be asked for; a picked one starts right away.
    if (mounted && _planned) await _ride();
  }

  /// Lets go of the trainer, so that another one or another app can have it.
  Future<void> _letGo() async {
    _device = null;
    await widget.trainer.disconnect();
    if (mounted) await _startScan();
  }

  /// Rides what was picked, or freely, and shows the summary afterwards.
  Future<void> _ride() async {
    if (_riding || widget.trainer.link.value != LinkState.connected) return;
    _riding = true;
    final navigator = Navigator.of(context);
    final ride = await navigator.push(
      MaterialPageRoute<Ride>(
        builder: (_) => switch (widget.route) {
          final route? => RouteRideScreen(
            route: route,
            trainer: widget.trainer,
            heartRate: widget.heartRate,
            store: widget.store,
            exporter: widget.exporter,
            settings: widget.settings,
            keepAwake: widget.keepAwake,
            weather: widget.weather,
          ),
          null => RideScreen(
            trainer: widget.trainer,
            heartRate: widget.heartRate,
            store: widget.store,
            exporter: widget.exporter,
            settings: widget.settings,
            keepAwake: widget.keepAwake,
            workout: widget.workout,
          ),
        },
      ),
    );
    if (mounted && _planned) widget.onPlanOver();
    if (ride != null && mounted) {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => SummaryScreen(
            ride: ride,
            store: widget.store,
            exporter: widget.exporter,
            ftp: widget.library.ftp,
          ),
        ),
      );
    }
    if (!mounted) return;
    // A ride may have been saved, or the FTP changed.
    await widget.library.refresh();
    _riding = false;
    // The ride screens let go of the trainer on the way out.
    _device = null;
    if (mounted) await _startScan();
  }

  @override
  Widget build(BuildContext context) {
    _tellTv(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Mein Trainer')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, box) {
              final trainer = LayoutBuilder(
                builder: (context, box) => Center(
                  child: SingleChildScrollView(
                    // No artwork where it would push Connect out of sight.
                    child: _held
                        ? _ready(context, art: box.maxHeight > 360)
                        : _trainerState(
                            context,
                            art: box.maxHeight > 360 && _problem == null,
                          ),
                  ),
                ),
              );
              final cards = [
                if (widget.workout case final workout?)
                  Card(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.fitness_center),
                      title: Text('Next: ${workout.name}'),
                      trailing: IconButton(
                        tooltip: 'Ride freely instead',
                        icon: const Icon(Icons.close),
                        onPressed: widget.onPlanOver,
                      ),
                    ),
                  ),
                if (widget.route case final route?)
                  Card(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.terrain),
                      title: Text('Next: ${route.name}'),
                      trailing: IconButton(
                        tooltip: 'Ride freely instead',
                        icon: const Icon(Icons.close),
                        onPressed: widget.onPlanOver,
                      ),
                    ),
                  ),
                StrapCard(
                  ble: widget.ble,
                  monitor: widget.heartRate,
                  settings: widget.settings,
                ),
                ProfileCard(
                  library: widget.library,
                  settings: widget.settings,
                  trainer: widget.trainer,
                ),
                _LastRide(
                  library: widget.library,
                  onOpen: widget.onOpenRide,
                  now: widget.trainer.now,
                ),
              ];
              // Sideways, the cards go beside the trainer instead of under it.
              return box.maxWidth > box.maxHeight
                  ? Row(
                      spacing: 12,
                      children: [
                        Expanded(child: trainer),
                        SizedBox(
                          width: 320,
                          child: Center(
                            child: SingleChildScrollView(
                              child: Column(children: cards),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: trainer),
                        ...cards,
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }

  /// The trainer is here: a free ride is one tap away.
  Widget _ready(BuildContext context, {required bool art}) {
    final theme = Theme.of(context);
    final lost = widget.trainer.link.value != LinkState.connected;
    return Column(
      spacing: 16,
      children: [
        if (art) const _TrainerIcon(),
        Text(_device!.name, style: theme.textTheme.headlineSmall),
        Text(
          lost
              ? 'Trainer lost. Pedal a few turns: it connects again by itself.'
              : 'Connected',
          textAlign: TextAlign.center,
        ),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            onPressed: lost ? null : _ride,
            child: Text(!_planned ? 'Start free ride' : 'Start'),
          ),
        ),
        TextButton(onPressed: _letGo, child: const Text('Disconnect')),
      ],
    );
  }

  /// Searching, found, connecting or what went wrong.
  Widget _trainerState(BuildContext context, {required bool art}) {
    final theme = Theme.of(context);
    final busy = _connectingTo != null;
    final problem = _problem;
    final devices = _found.values.toList();
    final searching = _scanning && devices.isEmpty && problem == null;
    final message = problem == null
        ? null
        : _ProblemCard(problem, details: _details);
    return Column(
      spacing: 16,
      children: [
        // Above everything, except under Connect: however long the message,
        // it must not push the button out of sight.
        if (devices.isEmpty) ?message,
        if (searching) ...[
          if (art) const _Searching(),
          Text('Looking for your trainer', style: theme.textTheme.titleLarge),
          const Text('Pedal a few turns to wake it.'),
        ] else if (devices.isEmpty && problem == null) ...[
          if (art) const _TrainerIcon(),
          Text('No trainer found', style: theme.textTheme.titleLarge),
          const Text('Pedal a few turns, then search again.'),
        ] else if (devices.isNotEmpty) ...[
          if (art) const _TrainerIcon(),
          for (final device in devices) ...[
            Text(device.name, style: theme.textTheme.headlineSmall),
            const Text('Ready to connect'),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: busy ? null : () => _connect(device),
                child: _connectingTo == device.id
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 12,
                        children: [
                          SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          ),
                          Text('Connecting…'),
                        ],
                      )
                    : Text(!_planned ? 'Connect' : 'Connect and start'),
              ),
            ),
          ],
        ],
        if (devices.isNotEmpty) ?message,
        if (!_scanning && !busy)
          TextButton.icon(
            onPressed: _startScan,
            icon: const Icon(Icons.refresh),
            label: const Text('Search again'),
          ),
      ],
    );
  }
}

/// What went wrong and what to do about it, with the technical side folded
/// away for whoever has to report it.
class _ProblemCard extends StatefulWidget {
  const _ProblemCard(this.message, {this.details});

  final String message;
  final String? details;

  @override
  State<_ProblemCard> createState() => _ProblemCardState();
}

class _ProblemCardState extends State<_ProblemCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = widget.details;
    return Card(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          children: [
            Text(widget.message, textAlign: TextAlign.center),
            if (details == null)
              const SizedBox(height: 8)
            else ...[
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onErrorContainer,
                ),
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Hide details' : 'Show details'),
              ),
              if (_open)
                SelectableText(details, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrainerIcon extends StatelessWidget {
  const _TrainerIcon();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 56,
      backgroundColor: colors.primaryContainer,
      child: Icon(
        Icons.directions_bike,
        size: 64,
        color: colors.onPrimaryContainer,
      ),
    );
  }
}

/// Rings spreading from the bike while the search goes on.
class _Searching extends StatefulWidget {
  const _Searching();

  @override
  State<_Searching> createState() => _SearchingState();
}

class _SearchingState extends State<_Searching>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _Rings(_pulse, Theme.of(context).colorScheme.primary),
        child: const SizedBox.square(
          dimension: 200,
          child: Center(child: _TrainerIcon()),
        ),
      ),
    );
  }
}

class _Rings extends CustomPainter {
  _Rings(this.pulse, this.color) : super(repaint: pulse);

  final Animation<double> pulse;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < 3; i++) {
      final t = (pulse.value + i / 3) % 1;
      canvas.drawCircle(
        center,
        56 + t * (size.width / 2 - 56),
        ring..color = color.withValues(alpha: 0.6 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.color != color;
}

/// A way back into the newest saved ride.
class _LastRide extends StatelessWidget {
  const _LastRide({
    required this.library,
    required this.onOpen,
    required this.now,
  });

  final RideLibrary library;
  final void Function(Ride) onOpen;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final ride = library.lastSaved;
        if (ride == null) return const SizedBox.shrink();
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            title: Text('Last ride · ${formatDay(ride.start, now())}'),
            subtitle: Text(
              '${formatDuration(ride.movingTime)} · '
              '${formatKm(ride.distanceM)} km',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpen(ride),
          ),
        );
      },
    );
  }
}
