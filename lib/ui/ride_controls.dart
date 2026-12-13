import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../rides/ride_recorder.dart';
import '../trainer/trainer_controller.dart';
import '../workouts/workout_runner.dart';
import 'effort.dart';

const _red = Color(0xffff5a5f);

/// Less steep, recording, steeper: along the bottom, within reach of a thumb.
class RideControls extends StatelessWidget {
  const RideControls({
    super.key,
    required this.trainer,
    required this.recorder,
    required this.onStop,
    this.runner,
    this.slopeButtons = true,
  });

  /// False on a route, which sets the slope itself.
  final bool slopeButtons;

  /// The workout in progress; its buttons take the place of the slope ones.
  final WorkoutRunner? runner;

  final TrainerController trainer;
  final RideRecorder recorder;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        recorder.recording,
        trainer.paused,
        trainer.slope,
        trainer.link,
        ?runner,
      ]),
      builder: (context, _) {
        final ready = trainer.link.value == LinkState.connected;
        final workout = runner == null || runner!.done ? null : runner;
        final slope = trainer.slope.value;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!slopeButtons)
                const SizedBox.square(dimension: 64)
              else if (workout == null)
                _RoundButton(
                  label: 'Less steep',
                  repeats: true,
                  onPressed: ready && slope > TrainerController.minSlope
                      ? () => trainer.changeSlope(-TrainerController.slopeStep)
                      : null,
                  child: const Icon(Icons.remove, size: 34),
                )
              else
                _adjust('Easier', -1, workout),
              Row(spacing: 12, children: _recording(ready)),
              if (!slopeButtons)
                const SizedBox.square(dimension: 64)
              else if (workout == null)
                _RoundButton(
                  label: 'Steeper',
                  repeats: true,
                  onPressed: ready && slope < TrainerController.maxSlope
                      ? () => trainer.changeSlope(TrainerController.slopeStep)
                      : null,
                  child: const Icon(Icons.add, size: 34),
                )
              else
                _adjust('Harder', 1, workout),
            ],
          ),
        );
      },
    );
  }

  /// Five percent at a time. The fitness test cannot be bent.
  Widget _adjust(String label, int by, WorkoutRunner workout) {
    if (workout.workout.isTest) return const SizedBox.square(dimension: 64);
    return _RoundButton(
      label: label,
      onPressed: () => workout.adjust(by),
      child: Text(
        label,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }

  /// Record; then Pause; then, while paused, Resume or Stop. Stopping takes two
  /// taps so that one stray touch cannot end a recording.
  List<Widget> _recording(bool ready) {
    if (!recorder.recording.value) {
      return [
        _RoundButton(
          label: 'Record',
          size: 72,
          color: _red,
          ring: true,
          onPressed: ready ? recorder.start : null,
          child: const Text(
            'REC',
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ];
    }
    if (!trainer.paused.value) {
      return [
        _RoundButton(
          label: 'Pause',
          size: 72,
          ring: true,
          onPressed: () => trainer.paused.value = true,
          child: const Icon(Icons.pause, size: 34),
        ),
      ];
    }
    return [
      _RoundButton(
        label: 'Resume',
        ring: true,
        onPressed: () => trainer.paused.value = false,
        child: const Icon(Icons.play_arrow, size: 34),
      ),
      _RoundButton(
        label: 'Stop',
        color: _red,
        ring: true,
        onPressed: onStop,
        child: const Icon(Icons.stop, size: 34),
      ),
    ];
  }
}

/// Large on purpose: it is pressed mid-effort with sweaty hands.
class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.label,
    required this.onPressed,
    required this.child,
    this.size = 64,
    this.color,
    this.ring = false,
    this.repeats = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;
  final double size;
  final Color? color;
  final bool ring;

  /// Whether holding it down presses it again and again.
  final bool repeats;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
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
            child: Container(
              width: widget.size,
              height: widget.size,
              padding: EdgeInsets.all(widget.ring ? 5 : 0),
              decoration: widget.ring
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    )
                  : null,
              child: Material(
                color: widget.color ?? Colors.white.withValues(alpha: 0.17),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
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
