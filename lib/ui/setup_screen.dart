/// What a new rider sees before anything else: find the trainer, say what you
/// weigh, and go.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ble/ble_transport.dart';
import '../heart_rate/heart_rate_monitor.dart';
import '../report/reporter.dart';
import '../settings/rider_profile.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import '../tv/tv_bar.dart';
import '../tv/tv_link.dart';
import 'report_screen.dart';
import 'road_scene.dart';
import 'strap_card.dart';

/// How the setup ended: with a trainer connected, ready for a first ride, or
/// without one, for a look around.
typedef SetupEnd = ({FoundDevice? trainer, bool ride});

/// Whether this is someone who has never used the app. Anyone with a trainer
/// remembered or anything entered about themselves has been here before.
Future<bool> isNewRider(SettingsStore settings) async {
  try {
    if (await settings.readSetupDone()) return false;
    if (await settings.readDevice(DeviceRole.trainer) != null) return false;
    if (await settings.readFtp() != null) return false;
    final profile = await settings.readProfile();
    return profile.weightKg == null &&
        profile.age == null &&
        profile.maxHeartRate == null;
  } catch (error) {
    // Better no setup than one in the way of somebody's ride.
    debugPrint('Looking for a new rider failed: $error');
    return false;
  }
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    required this.ble,
    required this.trainer,
    required this.heartRate,
    required this.settings,
    required this.onDone,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final SettingsStore settings;
  final void Function(SetupEnd) onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int _step = 0;
  FoundDevice? _trainer;
  int _weight = 75;

  void _found(FoundDevice trainer) => setState(() {
    _trainer = trainer;
    _step = 1;
  });

  void _weighed() {
    final profile = RiderProfile(weightKg: _weight.toDouble());
    widget.trainer.setRiderWeight(profile.weightKg);
    unawaited(
      widget.settings.writeProfile(profile).catchError((Object error) {
        debugPrint('Saving the weight failed: $error');
      }),
    );
    setState(() => _step = 2);
  }

  Future<void> _finish({required bool ride}) async {
    try {
      await widget.settings.writeSetupDone();
    } catch (error) {
      debugPrint('Remembering the setup failed: $error');
    }
    if (mounted) widget.onDone((trainer: _trainer, ride: ride));
  }

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ExcludeSemantics(child: _Dusk()),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    page.withValues(alpha: 0.45),
                    page.withValues(alpha: 0.7),
                    page,
                  ],
                ),
              ),
            ),
            SafeArea(
              child: switch (_step) {
                0 => _FindTrainer(
                  ble: widget.ble,
                  trainer: widget.trainer,
                  settings: widget.settings,
                  onFound: _found,
                  onSkip: () => _finish(ride: false),
                ),
                1 => _Step(
                  number: 2,
                  title: 'What do you weigh?',
                  words:
                      'So a hill feels as hard for you as it would outside. '
                      'It stays on your phone.',
                  middle: _Weight(
                    kilos: _weight,
                    onChanged: (kilos) => setState(() => _weight = kilos),
                  ),
                  button: 'Next',
                  onButton: _weighed,
                  link: 'Skip',
                  onLink: () => setState(() => _step = 2),
                ),
                _ => _Step(
                  number: 3,
                  title: 'You’re ready',
                  words: 'Add these now or any time later.',
                  middle: _Extras(
                    ble: widget.ble,
                    heartRate: widget.heartRate,
                    settings: widget.settings,
                  ),
                  button: 'Start riding',
                  onButton: () => _finish(ride: true),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The road at dusk, standing still.
class _Dusk extends StatefulWidget {
  const _Dusk();

  @override
  State<_Dusk> createState() => _DuskState();
}

class _DuskState extends State<_Dusk> {
  final _slope = ValueNotifier<double>(0);
  final _speed = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _slope.dispose();
    _speed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: RoadScene(slope: _slope, speed: _speed),
  );
}

/// One screen of the setup: one question, one big button under it.
class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.words,
    required this.middle,
    this.button,
    this.onButton,
    this.link,
    this.onLink,
  });

  final int number;
  final String title;
  final String words;
  final Widget middle;
  final String? button;
  final VoidCallback? onButton;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: box.maxHeight - 40,
              maxWidth: 520,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$number OF 3',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      words,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: const Color(0xffe4def5),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: middle,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (button case final words?)
                      SizedBox(
                        height: 62,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            textStyle: const TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: onButton,
                          child: Text(words),
                        ),
                      ),
                    const SizedBox(height: 6),
                    // Kept in place when there is none, so the button does
                    // not jump between steps.
                    Visibility(
                      visible: link != null,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: TextButton(
                        onPressed: onLink,
                        child: Text(link ?? ''),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Step one: looks for trainers for as long as it is on screen, and connects
/// to the one that is tapped.
class _FindTrainer extends StatefulWidget {
  const _FindTrainer({
    required this.ble,
    required this.trainer,
    required this.settings,
    required this.onFound,
    required this.onSkip,
  });

  final BleTransport ble;
  final TrainerController trainer;
  final SettingsStore settings;
  final void Function(FoundDevice) onFound;
  final VoidCallback onSkip;

  @override
  State<_FindTrainer> createState() => _FindTrainerState();
}

class _FindTrainerState extends State<_FindTrainer> {
  final _found = <String, FoundDevice>{};
  StreamSubscription<FoundDevice>? _scan;

  /// Counts up with every search and every attempt, so that what was under way
  /// before knows it has been overtaken.
  int _turn = 0;
  FoundDevice? _connecting;
  String? _problem;
  String? _details;
  String? _tried;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _turn++;
    _scan?.cancel();
    if (widget.trainer.link.value == LinkState.connecting) {
      unawaited(widget.trainer.disconnect());
    }
    super.dispose();
  }

  Future<void> _search() async {
    final turn = ++_turn;
    unawaited(_scan?.cancel());
    _scan = null;
    setState(() {
      _found.clear();
      _problem = null;
      _details = null;
    });
    try {
      await widget.ble.prepare();
      if (turn != _turn) return;
      _scan = widget.ble.scanForTrainers().listen(
        (device) => setState(() => _found[device.id] = device),
        onError: _failed,
      );
    } catch (error) {
      if (turn == _turn) _failed(error);
    }
  }

  void _failed(Object error) {
    if (!mounted) return;
    setState(() {
      _problem = error is BleProblem
          ? error.message
          : 'Could not search. Turn Bluetooth off and on, then try again.';
      _details = error is BleProblem ? error.details : '$error';
    });
  }

  Future<void> _connect(FoundDevice device) async {
    final turn = ++_turn;
    unawaited(_scan?.cancel());
    _scan = null;
    setState(() {
      _connecting = device;
      _tried = device.name;
      _problem = null;
      _details = null;
    });
    await widget.trainer.connect(device.id);
    if (turn != _turn || !mounted) return;
    if (widget.trainer.link.value != LinkState.connected) {
      setState(() {
        _connecting = null;
        _problem = widget.trainer.problem.value ?? 'Could not connect.';
        _details = widget.trainer.problemDetails;
      });
      return;
    }
    try {
      await widget.settings.writeDevice(DeviceRole.trainer, device);
    } catch (error) {
      debugPrint('Remembering the trainer failed: $error');
    }
    if (turn == _turn && mounted) widget.onFound(device);
  }

  void _report() => openReport(
    context,
    trainer: _tried,
    error: _problem == null
        ? 'The search found no trainer.'
        : [_problem!, ?_details].join('\n'),
  );

  Future<void> _help() async {
    final choice = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        Widget tip(IconData icon, String words) =>
            ListTile(leading: Icon(icon), title: Text(words));
        Widget choice(String words, VoidCallback then) => TextButton(
          onPressed: () => Navigator.pop(sheet, then),
          child: Text(words),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Try these',
                    style: Theme.of(sheet).textTheme.titleLarge,
                  ),
                ),
                tip(Icons.directions_bike, 'Pedal for ten seconds to wake it'),
                tip(Icons.power, 'Plug the trainer in, if it has a plug'),
                tip(
                  Icons.apps,
                  'Close Zwift or any other app that uses it: most trainers '
                  'talk to one app at a time',
                ),
                tip(Icons.bluetooth, 'Check that Bluetooth is on'),
                const SizedBox(height: 8),
                choice('Search again', _search),
                if (ReportScope.of(context) != null)
                  choice('Tell us what happened', _report),
                choice('Look around without a trainer', widget.onSkip),
              ],
            ),
          ),
        );
      },
    );
    if (mounted) choice?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final devices = _found.values.toList();
    final connecting = _connecting;
    final problem = _problem;
    return _Step(
      number: 1,
      title: devices.isEmpty && connecting == null
          ? 'Get on and pedal'
          : devices.length > 1 && connecting == null
          ? 'Which one is yours?'
          : 'There it is',
      words: devices.isEmpty && connecting == null
          ? 'Most trainers sleep until you turn the pedals. We’ll find yours.'
          : 'Tap your trainer to connect to it.',
      middle: Column(
        spacing: 12,
        children: [
          if (problem != null)
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  children: [
                    Text(problem, textAlign: TextAlign.center),
                    if (ReportScope.of(context) != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.onErrorContainer,
                        ),
                        onPressed: _report,
                        child: const Text('Tell us what happened'),
                      )
                    else
                      const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          if (connecting != null)
            _DeviceButton(name: connecting.name, busy: true)
          else
            for (final device in devices)
              _DeviceButton(name: device.name, onTap: () => _connect(device)),
          if (devices.isEmpty && connecting == null && problem == null)
            const _Looking(),
        ],
      ),
      button: problem != null && devices.isEmpty ? 'Try again' : null,
      onButton: _search,
      link: connecting == null ? 'I don’t see mine' : null,
      onLink: _help,
    );
  }
}

class _DeviceButton extends StatelessWidget {
  const _DeviceButton({required this.name, this.onTap, this.busy = false});

  final String name;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      leading: const Icon(Icons.directions_bike),
      title: Text(name),
      subtitle: Text(busy ? 'Connecting…' : 'Ready to connect'),
      trailing: busy
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 3),
            )
          : const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

/// A bike with a ring breathing around it, while nothing is found yet.
class _Looking extends StatefulWidget {
  const _Looking();

  @override
  State<_Looking> createState() => _LookingState();
}

class _LookingState extends State<_Looking>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _breath,
          builder: (context, child) => Container(
            width: 168,
            height: 168,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.08 + 0.1 * _breath.value),
            ),
            child: child,
          ),
          child: Icon(Icons.directions_bike, size: 76, color: color),
        ),
      ),
    );
  }
}

/// A number with a minus and a plus, which keep counting while held.
class _Weight extends StatelessWidget {
  const _Weight({required this.kilos, required this.onChanged});

  final int kilos;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text.rich(
          TextSpan(
            text: '$kilos',
            children: const [
              TextSpan(
                text: ' kg',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w500,
                  color: Color(0xffc3bfd8),
                ),
              ),
            ],
          ),
          style: const TextStyle(
            fontSize: 112,
            height: 1,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 48,
        children: [
          _Held(
            label: 'Lighter',
            icon: Icons.remove,
            onStep: () {
              if (kilos > 30) onChanged(kilos - 1);
            },
          ),
          _Held(
            label: 'Heavier',
            icon: Icons.add,
            onStep: () {
              if (kilos < 200) onChanged(kilos + 1);
            },
          ),
        ],
      ),
    ],
  );
}

class _Held extends StatefulWidget {
  const _Held({required this.label, required this.icon, required this.onStep});

  final String label;
  final IconData icon;
  final VoidCallback onStep;

  @override
  State<_Held> createState() => _HeldState();
}

class _HeldState extends State<_Held> {
  Timer? _repeat;

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPressStart: (_) => _repeat = Timer.periodic(
      const Duration(milliseconds: 90),
      (_) => widget.onStep(),
    ),
    onLongPressEnd: (_) => _stop(),
    onLongPressCancel: _stop,
    child: IconButton.filledTonal(
      // No tooltip: it would take the long press for itself.
      icon: Icon(widget.icon, semanticLabel: widget.label),
      iconSize: 40,
      padding: const EdgeInsets.all(20),
      onPressed: widget.onStep,
    ),
  );
}

/// The heart rate strap and the TV, for those who have them.
class _Extras extends StatelessWidget {
  const _Extras({
    required this.ble,
    required this.heartRate,
    required this.settings,
  });

  final BleTransport ble;
  final HeartRateMonitor heartRate;
  final SettingsStore settings;

  @override
  Widget build(BuildContext context) {
    final link = TvScope.of(context);
    return Column(
      spacing: 8,
      children: [
        StrapCard(ble: ble, monitor: heartRate, settings: settings),
        if (link != null)
          ValueListenableBuilder(
            valueListenable: link.status,
            builder: (context, status, _) {
              final (words, onTap) = switch (status) {
                TvStatus.off => ('If you have an Android TV', link.show),
                TvStatus.looking => ('Looking for your TV…', null),
                TvStatus.asking => ('Look at your TV', null),
                TvStatus.reconnecting => ('Connecting…', null),
                TvStatus.connected => ('Connected', null),
                TvStatus.refused => (
                  'Your TV didn’t allow this phone. Tap to try again',
                  link.show,
                ),
                TvStatus.outdated => (
                  'Update Mein Trainer on your TV, then tap here',
                  link.show,
                ),
                TvStatus.notFound => (
                  'No TV found. Open Mein Trainer on it, then tap here',
                  link.show,
                ),
              };
              return Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(
                    status == TvStatus.connected
                        ? Icons.connected_tv
                        : Icons.tv,
                  ),
                  title: const Text('Ride on your TV'),
                  subtitle: Text(words),
                  trailing: status == TvStatus.connected
                      ? const Icon(Icons.check)
                      : onTap == null
                      ? null
                      : const Icon(Icons.add),
                  onTap: onTap,
                ),
              );
            },
          ),
      ],
    );
  }
}
