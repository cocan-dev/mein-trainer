import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../trainer/trainer_controller.dart';
import '../workouts/workout_runner.dart';
import 'effort.dart';

const _red = Color(0xffff5a5f);
const _key = Color(0xff24274d);

/// One wide bar to pause, with less steep and steeper beside it: along the
/// bottom, within reach of a thumb.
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
        child: Row(
          spacing: 12,
          children: trainer.paused.value ? _paused() : _riding(),
        ),
      ),
    );
  }

  /// Resume or End. The ride records by itself, so there is nothing to start.
  List<Widget> _paused() => [
    Expanded(
      flex: 3,
      child: _Bar(
        label: 'Resume',
        icon: Icons.play_arrow,
        colors: const [Color(0xff3fc998), Color(0xff178a65)],
        onPressed: () => trainer.paused.value = false,
      ),
    ),
    Expanded(
      flex: 2,
      child: _Bar(label: 'End ride', icon: Icons.stop, onPressed: onEnd),
    ),
  ];

  List<Widget> _riding() {
    final ready = trainer.link.value == LinkState.connected;
    final workout = runner == null || runner!.done ? null : runner;
    final slope = trainer.slope.value;
    final pause = Expanded(
      child: _Bar(
        label: 'Pause',
        icon: Icons.pause,
        colors: const [Color(0xff3a3e75), _key],
        onPressed: () => trainer.paused.value = true,
      ),
    );
    if (!slopeButtons) return [pause];
    if (workout != null) {
      return [
        _adjust('Easier', -1, workout),
        pause,
        _adjust('Harder', 1, workout),
      ];
    }
    return [
      _Key(
        label: 'Less steep',
        repeats: true,
        onPressed: ready && slope > TrainerController.minSlope
            ? () => trainer.changeSlope(-TrainerController.slopeStep)
            : null,
        child: const Icon(Icons.remove, size: 32),
      ),
      pause,
      _Key(
        label: 'Steeper',
        repeats: true,
        onPressed: ready && slope < TrainerController.maxSlope
            ? () => trainer.changeSlope(TrainerController.slopeStep)
            : null,
        child: const Icon(Icons.add, size: 32),
      ),
    ];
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
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;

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
              width: 60,
              height: _Bar.height,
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

/// The slope, on a road sign in the color of the climb. Tapping it flattens
/// the road.
class SlopeSign extends StatelessWidget {
  const SlopeSign({super.key, required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([trainer.slope, trainer.link]),
      builder: (context, _) {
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: slopeColor(slope),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${slope.toStringAsFixed(1)} %',
                      style: const TextStyle(
                        color: Color(0xff101418),
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: 5,
                    height: 30,
                    child: ColoredBox(color: Color(0xff8b8f99)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
