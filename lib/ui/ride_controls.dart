import 'package:material_ui/material_ui.dart';

import '../trainer/trainer_controller.dart';
import 'effort.dart';
import 'format.dart';
import 'ride_hud.dart';

const _red = Color(0xffff5a5f);

/// Resume or End, on a paused ride. The ride records by itself, so there is
/// nothing to start.
class RideControls extends StatelessWidget {
  const RideControls({super.key, required this.trainer, required this.onEnd});

  final TrainerController trainer;

  /// Asks to end the ride.
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _Bar(
          label: 'Resume',
          icon: Icons.play_arrow,
          colors: const [Color(0xff3fc998), Color(0xff178a65)],
          onPressed: () => trainer.paused.value = false,
        ),
        _Bar(label: 'End ride', icon: Icons.stop, onPressed: onEnd),
      ],
    ),
  );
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
                  style: hudStyle(34, color: slopeColor(slope)),
                ),
                Text(
                  'slope',
                  style: hudStyle(14, color: hudQuiet, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A paused ride: the sign across the screen, and the two ways on from it.
class PausedLayer extends StatelessWidget {
  const PausedLayer({super.key, required this.trainer, required this.onEnd});

  final TrainerController trainer;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x8c07051a),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final sign = PausedSign(trainer: trainer);
          final buttons = ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: RideControls(trainer: trainer, onEnd: onEnd),
          );
          return box.maxWidth > box.maxHeight
              ? Row(
                  children: [
                    Expanded(child: sign),
                    Expanded(child: Center(child: buttons)),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: sign),
                    buttons,
                  ],
                );
        },
      ),
    ),
  );
}

/// Says across the middle of the screen that the ride is paused.
class PausedSign extends StatelessWidget {
  const PausedSign({super.key, required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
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
    );
  }
}
