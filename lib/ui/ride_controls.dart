import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../trainer/trainer_controller.dart';
import '../workouts/workout_runner.dart';
import 'effort.dart';
import 'format.dart';

const _red = Color(0xffff5a5f);
const _key = Color(0xff24274d);

/// The buttons of a ride, along the bottom within reach of a thumb: the slope
/// with flatter and steeper beside it, and one wide bar to pause.
class RideControls extends StatelessWidget {
  const RideControls({
    super.key,
    required this.trainer,
    required this.onEnd,
    this.runner,
    this.slopeButtons = true,
  });

  /// False on a route, which sets the slope itself.
  final bool slopeButtons;

  /// The workout in progress; its buttons take the place of the slope ones.
  final WorkoutRunner? runner;

  final TrainerController trainer;

  /// Asks to end the ride.
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        trainer.paused,
        trainer.slope,
        trainer.link,
        ?runner,
      ]),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
        child: trainer.paused.value
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: _paused(),
              )
            : _riding(),
      ),
    );
  }

  /// Resume or End. The ride records by itself, so there is nothing to start.
  List<Widget> _paused() => [
    _Bar(
      label: 'Resume',
      icon: Icons.play_arrow,
      colors: const [Color(0xff3fc998), Color(0xff178a65)],
      onPressed: () => trainer.paused.value = false,
    ),
    _Bar(label: 'End ride', icon: Icons.stop, onPressed: onEnd),
  ];

  Widget _riding() {
    final workout = runner == null || runner!.done ? null : runner;
    final pause = _Bar(
      label: 'Pause',
      icon: Icons.pause,
      colors: const [Color(0xff3a3e75), _key],
      onPressed: () => trainer.paused.value = true,
    );
    if (!slopeButtons) return pause;
    if (workout != null) {
      return Row(
        spacing: 12,
        children: [
          _adjust('Easier', -1, workout),
          Expanded(child: pause),
          _adjust('Harder', 1, workout),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [_slope(), pause],
    );
  }

  /// How steep the road is, between the two buttons that change it.
  Widget _slope() {
    final ready = trainer.link.value == LinkState.connected;
    final slope = trainer.slope.value;
    Widget key(String label, IconData icon, double? by) => _Key(
      label: label,
      width: 96,
      height: 64,
      repeats: true,
      onPressed: ready && by != null ? () => trainer.changeSlope(by) : null,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28),
            Text(
              label,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xd9171a3a),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0x1fffffff)),
      ),
      child: Row(
        children: [
          key(
            'Flatter',
            Icons.remove,
            slope > TrainerController.minSlope
                ? -TrainerController.slopeStep
                : null,
          ),
          Expanded(child: SlopeReadout(trainer: trainer)),
          key(
            'Steeper',
            Icons.add,
            slope < TrainerController.maxSlope
                ? TrainerController.slopeStep
                : null,
          ),
        ],
      ),
    );
  }

  /// Five percent at a time. The fitness test cannot be bent.
  Widget _adjust(String label, int by, WorkoutRunner workout) {
    if (workout.workout.isTest) return const SizedBox.shrink();
    return _Key(
      label: label,
      onPressed: () => workout.adjust(by),
      child: Text(
        label,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// The big button, with its name on it. Without [colors] it is only outlined,
/// in red: the one that ends something.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.colors,
  });

  static const height = 68.0;

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final color = colors == null ? const Color(0xffff8a8d) : Colors.white;
    const shape = BorderRadius.all(Radius.circular(height / 2));
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          height: height,
          decoration: BoxDecoration(
            borderRadius: shape,
            gradient: colors == null
                ? null
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors!,
                  ),
            border: colors == null
                ? Border.all(color: _red, width: 2)
                : Border.all(color: const Color(0x26ffffff)),
            boxShadow: colors == null
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x70000000),
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
          ),
          child: InkWell(
            borderRadius: shape,
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Icon(icon, size: 30, color: color),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ],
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

/// A key beside the bar. Large on purpose: it is pressed mid-effort with sweaty
/// hands.
class _Key extends StatefulWidget {
  const _Key({
    required this.label,
    required this.onPressed,
    required this.child,
    this.repeats = false,
    this.width = 60,
    this.height = _Bar.height,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;
  final double width;
  final double height;

  /// Whether holding it down presses it again and again.
  final bool repeats;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  static const _every = Duration(milliseconds: 150);

  Timer? _timer;

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _hold() {
    widget.onPressed?.call();
    // Reads the widget each time: the button may have become disabled.
    _timer = Timer.periodic(_every, (_) => widget.onPressed?.call());
  }

  void _release() => _timer?.cancel();

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final repeats = widget.repeats && enabled;
    const shape = BorderRadius.all(Radius.circular(20));
    return Tooltip(
      message: widget.label,
      // Holding the button down is for repeating, not for the name.
      triggerMode: TooltipTriggerMode.manual,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: GestureDetector(
            onLongPressStart: repeats ? (_) => _hold() : null,
            onLongPressEnd: repeats ? (_) => _release() : null,
            onLongPressCancel: repeats ? _release : null,
            child: SizedBox(
              width: widget.width,
              height: widget.height,
              child: Material(
                color: _key,
                shape: const RoundedRectangleBorder(
                  borderRadius: shape,
                  side: BorderSide(color: Color(0x22ffffff)),
                ),
                child: InkWell(
                  borderRadius: shape,
                  onTap: widget.onPressed,
                  child: Center(
                    child: IconTheme.merge(
                      data: const IconThemeData(color: Colors.white),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white),
                        child: widget.child,
                      ),
                    ),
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

/// The slope in figures, in the color of the climb. Tapping it flattens the
/// road.
class SlopeReadout extends StatelessWidget {
  const SlopeReadout({super.key, required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    final slope = trainer.slope.value;
    return Tooltip(
      message: 'Flat road',
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: trainer.link.value == LinkState.connected
              ? () => trainer.setSlope(0)
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${slope.toStringAsFixed(1)} %',
                  style: TextStyle(
                    color: slopeColor(slope),
                    fontSize: 32,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Text(
                  'slope',
                  style: TextStyle(color: Color(0xffc9c6e8), fontSize: 15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says across the middle of the screen that the ride is paused.
class PausedSign extends StatelessWidget {
  const PausedSign({super.key, required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ColoredBox(
        color: const Color(0x8c07051a),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  trainer.movingTime,
                  trainer.distanceMeters,
                ]),
                builder: (context, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: const BoxDecoration(
                        color: Color(0xe62b2650),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pause_rounded,
                        size: 64,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Paused',
                      style: TextStyle(
                        fontSize: 72,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${formatDuration(trainer.movingTime.value)} · '
                      '${formatKm(trainer.distanceMeters.value)} km',
                      style: const TextStyle(
                        fontSize: 28,
                        color: Color(0xffc9c6e8),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
