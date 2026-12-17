import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../weather/weather.dart';
import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_store.dart';
import '../routes/race.dart';
import '../routes/route_ride.dart';
import '../settings/rider_choice.dart';
import '../settings/settings_store.dart';
import '../report/reporter.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_message.dart';
import 'rider_art.dart';
import '../backup/your_data.dart';
import 'report_screen.dart';
import 'your_data_screen.dart';
import 'rider_picker.dart';
import 'road_scene.dart';
import '../workouts/workout.dart';
import 'format.dart';
import 'profile_card.dart';
import 'ride_library.dart';
import 'ride_screen.dart';
import 'route_ride_screen.dart';
import 'setup_screen.dart';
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
    this.race,
    required this.onPlanOver,
    this.setUp,
  });

  /// How the first-time setup ended: with the trainer already connected, and
  /// perhaps with the first ride asked for.
  final SetupEnd? setUp;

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

  /// The rules [route] is to be raced by; null rides it without racing.
  final RaceRules? race;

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

  /// The trainer last tried, for a report about it.
  String? _tried;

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
    final handedOver = widget.setUp?.trainer;
    if (handedOver != null &&
        widget.trainer.link.value == LinkState.connected) {
      _device = handedOver;
      _mayAutoConnect = false;
      unawaited(_readRider());
      if (widget.setUp!.ride) {
        // "Start riding" was the tap; there is no second one to make.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _ride();
        });
      }
    } else {
      _startScan();
    }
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
        (widget.workout == old.workout &&
            widget.route == old.route &&
            widget.race == old.race)) {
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
    _tried = device.name;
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
            race: widget.race,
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

  /// Who rides, what they weigh and their heart rate strap.
  Future<void> _openProfile() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ProfileSheet(
        ble: widget.ble,
        heartRate: widget.heartRate,
        settings: widget.settings,
        library: widget.library,
        trainer: widget.trainer,
      ),
    );
    // The rider on the TV may have changed.
    await _readRider();
  }

  @override
  Widget build(BuildContext context) {
    _tellTv(context);
    final cards = [
      if (widget.workout case final workout?)
        _plan(Icons.fitness_center, workout.name),
      if (widget.route case final route?)
        _plan(
          widget.race == null ? Icons.terrain : Icons.flag,
          widget.race == null ? route.name : 'race on ${route.name}',
        ),
      // Only until it is filled in: after that it lives behind the button.
      ListenableBuilder(
        listenable: widget.library,
        builder: (context, _) =>
            widget.library.rides != null &&
                widget.library.ftp == null &&
                widget.library.profile.sex == null &&
                widget.library.profile.weightKg == null &&
                widget.library.profile.age == null
            ? ProfileCard(
                library: widget.library,
                settings: widget.settings,
                trainer: widget.trainer,
              )
            : const SizedBox.shrink(),
      ),
      _WeekCard(library: widget.library, now: widget.trainer.now),
      _LastRide(
        library: widget.library,
        onOpen: widget.onOpenRide,
        now: widget.trainer.now,
      ),
    ];
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, screen) {
          final wide = screen.maxWidth > screen.maxHeight;
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: screen.maxHeight * (wide ? 1 : 0.74),
                child: const _Backdrop(),
              ),
              Positioned.fill(
                child: SafeArea(
                  child: Column(
                    children: [
                      _topBar(context),
                      Expanded(child: wide ? _wide(cards) : _tall(cards)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _topBar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 12, 0),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            'Col du Sofa',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const TvButton(),
        IconButton.filledTonal(
          tooltip: 'Profile',
          icon: const Icon(Icons.person_outline),
          onPressed: _openProfile,
        ),
      ],
    ),
  );

  Widget _plan(IconData icon, String name) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: ListTile(
      leading: Icon(icon),
      title: Text('Next: $name'),
      trailing: IconButton(
        tooltip: 'Ride freely instead',
        icon: const Icon(Icons.close),
        onPressed: widget.onPlanOver,
      ),
    ),
  );

  Widget _state(double gap) => _held ? _ready(gap) : _trainerState(gap);

  Widget _tall(List<Widget> cards) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: EdgeInsets.only(top: box.maxHeight > 560 ? 36 : 12),
              // Room for the sunset, where there is room.
              child: _state(box.maxHeight > 600 ? box.maxHeight * 0.17 : 16),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(children: cards),
            ),
          ],
        ),
      ),
    ),
  );

  /// Sideways, the cards go beside the trainer instead of under it.
  Widget _wide(List<Widget> cards) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 12,
      children: [
        Expanded(
          child: Center(child: SingleChildScrollView(child: _state(16))),
        ),
        SizedBox(
          width: 320,
          child: Center(
            child: SingleChildScrollView(child: Column(children: cards)),
          ),
        ),
      ],
    ),
  );

  Widget _headline(String words) => Text(
    words,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.headlineLarge
        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
  );

  Widget _words(String words) => Text(
    words,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: const Color(0xffe4def5)),
  );

  /// A dot and a few words on glass: how it is going with the trainer.
  Widget _pill(List<Widget> children) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    decoration: BoxDecoration(
      color: const Color(0xcc2b2650),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: const Color(0x1fffffff)),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: children,
      ),
    ),
  );

  Widget _dot(Color color) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox.square(dimension: 10),
  );

  /// The heart rate strap, once there is one.
  Widget _strap() => ListenableBuilder(
    listenable: Listenable.merge([
      widget.heartRate.strap,
      widget.heartRate.link,
      widget.heartRate.bpm,
    ]),
    builder: (context, _) {
      if (widget.heartRate.strap.value == null) return const SizedBox.shrink();
      final bpm = widget.heartRate.bpm.value;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _pill([
          const Icon(Icons.favorite, size: 16, color: Color(0xffff7d7d)),
          Text(
            widget.heartRate.link.value != LinkState.connected
                ? 'Looking for your strap…'
                : bpm == null
                ? 'Strap connected'
                : '$bpm bpm',
          ),
        ]),
      );
    },
  );

  Widget _bigButton({
    required VoidCallback? onPressed,
    required Widget child,
  }) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 520),
    child: SizedBox(
      width: double.infinity,
      height: 66,
      child: FilledButton(
        style: FilledButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: 'Outfit',
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        onPressed: onPressed,
        child: child,
      ),
    ),
  );

  /// The trainer is here: a free ride is one tap away.
  Widget _ready(double gap) {
    final lost = widget.trainer.link.value != LinkState.connected;
    return Column(
      children: [
        _headline(lost ? 'Trainer lost' : 'Ready to ride?'),
        const SizedBox(height: 12),
        _pill([
          _dot(lost ? const Color(0xfff0a04b) : const Color(0xff4ade80)),
          Text(_device!.name),
          if (!lost) const Text('Connected'),
        ]),
        _strap(),
        if (lost) ...[
          const SizedBox(height: 12),
          _words('Pedal a few turns: it connects again by itself.'),
        ],
        SizedBox(height: gap),
        _bigButton(
          onPressed: lost ? null : _ride,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                const Icon(Icons.play_arrow, size: 30),
                Text(!_planned ? 'Start free ride' : 'Start'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        TextButton(onPressed: _letGo, child: const Text('Disconnect')),
      ],
    );
  }

  /// Searching, found, connecting or what went wrong.
  Widget _trainerState(double gap) {
    final busy = _connectingTo != null;
    final problem = _problem;
    final devices = _found.values.toList();
    final searching = _scanning && devices.isEmpty && problem == null;
    final message = problem == null
        ? null
        : _ProblemCard(problem, details: _details, trainer: _tried);
    return Column(
      spacing: 16,
      children: [
        // Above everything, except under Connect: however long the message,
        // it must not push the button out of sight.
        if (devices.isEmpty) ?message,
        if (searching) ...[
          _headline('Looking for your trainer'),
          _words('Pedal a few turns to wake it.'),
          if (gap > 40) const _Searching(),
        ] else if (devices.isEmpty && problem == null) ...[
          _headline('No trainer found'),
          _words('Pedal a few turns, then search again.'),
          if (gap > 40) SizedBox(height: gap - 16),
        ] else if (devices.isNotEmpty) ...[
          for (final device in devices) ...[
            _headline(device.name),
            _pill([
              _dot(const Color(0xffb9b2d0)),
              const Text('Ready to connect'),
            ]),
            if (problem == null && devices.length == 1)
              SizedBox(height: (gap - 32).clamp(0, double.infinity)),
            _bigButton(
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
          ],
        ],
        if (devices.isNotEmpty) ?message,
        if (!_scanning && !busy) ...[
          TextButton.icon(
            onPressed: _startScan,
            icon: const Icon(Icons.refresh),
            label: const Text('Search again'),
          ),
          // A trainer that never shows up leaves no message to report from.
          if (devices.isEmpty &&
              problem == null &&
              ReportScope.of(context) != null)
            TextButton(
              onPressed: () =>
                  openReport(context, error: 'The search found no trainer.'),
              child: const Text('Tell us what happened'),
            ),
        ],
      ],
    );
  }
}

/// The road at dusk from the ride screens, standing still, fading into the
/// page below it.
class _Backdrop extends StatefulWidget {
  const _Backdrop();

  @override
  State<_Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<_Backdrop> {
  final _slope = ValueNotifier<double>(0);
  final _speed = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _slope.dispose();
    _speed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: RoadScene(slope: _slope, speed: _speed),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.66, 1],
                colors: [
                  page.withValues(alpha: 0.25),
                  page.withValues(alpha: 0.1),
                  page,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who rides, what they weigh and their heart rate strap.
class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({
    required this.ble,
    required this.heartRate,
    required this.settings,
    required this.library,
    required this.trainer,
  });

  final BleTransport ble;
  final HeartRateMonitor heartRate;
  final SettingsStore settings;
  final RideLibrary library;
  final TrainerController trainer;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  RiderChoice _choice = const RiderChoice();

  @override
  void initState() {
    super.initState();
    // A change to the profile can change the rider with it.
    widget.library.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.library.removeListener(_load);
    super.dispose();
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
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                'Profile',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ListenableBuilder(
              listenable: widget.library,
              builder: (context, _) => RiderRow(
                choice: _choice,
                sex: widget.library.profile.sex,
                onChoose: _choose,
              ),
            ),
            ProfileCard(
              library: widget.library,
              settings: widget.settings,
              trainer: widget.trainer,
            ),
            StrapCard(
              ble: widget.ble,
              monitor: widget.heartRate,
              settings: widget.settings,
            ),
            if (DataScope.of(context) case final data?)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.lock_outline),
                    title: const Text('Backup and privacy'),
                    subtitle: const Text(
                      'Backup, what leaves the phone, delete',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => YourDataScreen(data: data),
                      ),
                    ),
                  ),
                ),
              ),
            if (ReportScope.of(context) != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.chat_bubble_outline),
                    title: const Text('Report a problem'),
                    subtitle: const Text('Or tell us an idea'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _report,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _report() async {
    String? trainer;
    try {
      trainer = (await widget.settings.readDevice(DeviceRole.trainer))?.name;
    } catch (error) {
      debugPrint('Reading the remembered trainer failed: $error');
    }
    if (mounted) await openReport(context, trainer: trainer);
  }
}

/// What went wrong and what to do about it, with the technical side folded
/// away for whoever has to report it.
class _ProblemCard extends StatefulWidget {
  const _ProblemCard(this.message, {this.details, this.trainer});

  final String message;
  final String? details;
  final String? trainer;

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
            if (ReportScope.of(context) != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onErrorContainer,
                ),
                onPressed: () => openReport(
                  context,
                  trainer: widget.trainer,
                  error: [widget.message, ?details].join('\n'),
                ),
                child: const Text('Tell us what happened'),
              ),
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
      radius: 44,
      backgroundColor: colors.primaryContainer,
      child: Icon(
        Icons.directions_bike,
        size: 48,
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
          dimension: 160,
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
        44 + t * (size.width / 2 - 44),
        ring..color = color.withValues(alpha: 0.6 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.color != color;
}

/// How much was ridden since Monday.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.library, required this.now});

  final RideLibrary library;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final saved = library.rides?.where((ride) => ride.saved).toList();
        if (saved == null || saved.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final quiet = theme.colorScheme.onSurfaceVariant;
        final today = now().toLocal();
        DateTime day(DateTime t) => DateTime.utc(t.year, t.month, t.day);
        final monday = day(today).subtract(Duration(days: today.weekday - 1));
        final days = List.filled(7, Duration.zero);
        var rides = 0;
        var meters = 0.0;
        for (final ride in saved) {
          final at = day(ride.start.toLocal()).difference(monday).inDays;
          if (at < 0 || at > 6) continue;
          days[at] += ride.movingTime;
          rides++;
          meters += ride.distanceM;
        }
        final total = days.fold(Duration.zero, (a, b) => a + b);
        final longest = days.fold(
          1,
          (most, d) => d.inSeconds > most ? d.inSeconds : most,
        );
        return Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'This week',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: quiet,
                        ),
                      ),
                      Text(
                        rides == 1 ? '1 ride' : '$rides rides',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        rides == 0
                            ? 'Nothing yet'
                            : '${formatLength(total)} · '
                                  '${(meters / 1000).round()} km',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: quiet,
                        ),
                      ),
                    ],
                  ),
                ),
                ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      for (final (i, letter) in const [
                        'M',
                        'T',
                        'W',
                        'T',
                        'F',
                        'S',
                        'S',
                      ].indexed)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 3,
                          children: [
                            Container(
                              width: 10,
                              height: 42,
                              alignment: Alignment.bottomCenter,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: days[i] == Duration.zero
                                  ? null
                                  : Container(
                                      height:
                                          10 + 32 * days[i].inSeconds / longest,
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                            ),
                            Text(
                              letter,
                              style: TextStyle(fontSize: 10, color: quiet),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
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
              '${ride.label?.name ?? 'Ride'} · ${formatLength(ride.movingTime)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpen(ride),
          ),
        );
      },
    );
  }
}
