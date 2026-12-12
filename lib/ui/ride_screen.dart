import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../trainer/trainer_controller.dart';
import 'live_text.dart';

/// Live numbers and the slope control.
class RideScreen extends StatefulWidget {
  const RideScreen({super.key, required this.trainer, required this.keepAwake});

  final TrainerController trainer;
  final Future<void> Function(bool) keepAwake;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  TrainerController get trainer => widget.trainer;

  @override
  void initState() {
    super.initState();
    widget.keepAwake(true);
  }

  @override
  void dispose() {
    widget.keepAwake(false);
    super.dispose();
  }

  Future<void> _confirmEnd() async {
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End ride?'),
        content: const Text('Version 1 does not save rides yet.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep riding'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End ride'),
          ),
        ],
      ),
    );
    if (end != true || !mounted) return;
    await trainer.disconnect();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Slope ride'),
          leading: IconButton(
            tooltip: 'End ride',
            icon: const Icon(Icons.close),
            onPressed: _confirmEnd,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              _Status(trainer: trainer),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final numbers = _Numbers(trainer: trainer);
                    final slope = _SlopePanel(trainer: trainer);
                    return box.maxWidth > box.maxHeight
                        ? Row(
                            children: [
                              Expanded(flex: 3, child: numbers),
                              Expanded(flex: 2, child: slope),
                            ],
                          )
                        : Column(
                            children: [
                              Expanded(flex: 3, child: numbers),
                              Expanded(flex: 2, child: slope),
                            ],
                          );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Connection trouble and other messages, only when there are any.
class _Status extends StatelessWidget {
  const _Status({required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([trainer.link, trainer.problem]),
      builder: (context, _) {
        final link = trainer.link.value;
        final problem = trainer.problem.value;
        if (link == LinkState.connected && problem == null) {
          return const SizedBox.shrink();
        }
        return ColoredBox(
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            title: Text(
              link == LinkState.connecting
                  ? 'Connecting…'
                  : problem ?? 'Not connected.',
            ),
            trailing: link == LinkState.disconnected
                ? FilledButton(
                    onPressed: trainer.reconnect,
                    child: const Text('Reconnect'),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          flex: 3,
          child: _Metric<int?>('Power', 'W', trainer.power, _whole),
        ),
        Expanded(
          flex: 2,
          child: Row(
            children: [
              Expanded(
                child: _Metric<int?>('Cadence', 'rpm', trainer.cadence, _whole),
              ),
              Expanded(
                child: _Metric<double?>(
                  'Speed',
                  'km/h',
                  trainer.speed,
                  (v) => v == null ? '–' : v.toStringAsFixed(1),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: Row(
            children: [
              Expanded(
                child: _Metric<double>(
                  'Distance',
                  'km',
                  trainer.distanceMeters,
                  (m) => (m / 1000).toStringAsFixed(2),
                ),
              ),
              Expanded(
                child: _Metric<Duration>(
                  'Time',
                  'moving',
                  trainer.movingTime,
                  _clock,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _whole(int? value) => value?.toString() ?? '–';

  static String _clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final rest = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return d.inHours > 0 ? '${d.inHours}:$rest' : rest;
  }
}

class _Metric<T> extends StatelessWidget {
  const _Metric(this.label, this.unit, this.value, this.format);

  final String label;
  final String unit;
  final ValueListenable<T> value;
  final String Function(T) format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Text('$label · $unit', style: theme.textTheme.titleMedium),
            Expanded(
              child: FittedBox(
                child: RepaintBoundary(
                  child: LiveText<T>(
                    value,
                    format,
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlopePanel extends StatelessWidget {
  const _SlopePanel({required this.trainer});

  final TrainerController trainer;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ListenableBuilder(
          listenable: Listenable.merge([trainer.slope, trainer.link]),
          builder: (context, _) {
            final slope = trainer.slope.value;
            final ready = trainer.link.value == LinkState.connected;
            return Column(
              children: [
                Text('Slope', style: Theme.of(context).textTheme.titleMedium),
                Expanded(
                  child: Row(
                    children: [
                      _StepButton(
                        icon: Icons.remove,
                        label: 'Less steep',
                        onPressed: ready && slope > TrainerController.minSlope
                            ? () => trainer.changeSlope(
                                -TrainerController.slopeStep,
                              )
                            : null,
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${slope.toStringAsFixed(1)} %',
                            style: Theme.of(context).textTheme.displayLarge,
                          ),
                        ),
                      ),
                      _StepButton(
                        icon: Icons.add,
                        label: 'Steeper',
                        onPressed: ready && slope < TrainerController.maxSlope
                            ? () => trainer.changeSlope(
                                TrainerController.slopeStep,
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
                Slider(
                  value: slope,
                  min: TrainerController.minSlope,
                  max: TrainerController.maxSlope,
                  onChanged: ready ? trainer.setSlope : null,
                ),
                TextButton(
                  onPressed: ready ? () => trainer.setSlope(0) : null,
                  child: const Text('Flat road'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // Large on purpose: it is pressed mid-effort with sweaty hands.
    return IconButton.filledTonal(
      tooltip: label,
      iconSize: 40,
      padding: const EdgeInsets.all(16),
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }
}
