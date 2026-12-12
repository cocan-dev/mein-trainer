import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../heart_rate/heart_rate_monitor.dart';
import '../rides/ride.dart';
import '../rides/ride_exporter.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import '../settings/settings_store.dart';
import '../trainer/trainer_controller.dart';
import 'format.dart';
import 'ftp_dialog.dart';
import 'live_text.dart';
import 'power_panel.dart';
import 'ride_trace.dart';
import 'slope_panel.dart';
import 'summary_screen.dart';

/// Live numbers, the slope control and recording. Closes with the [Ride] that
/// was still being recorded, if any.
class RideScreen extends StatefulWidget {
  const RideScreen({
    super.key,
    required this.trainer,
    required this.heartRate,
    required this.store,
    required this.exporter,
    required this.settings,
    required this.keepAwake,
  });

  final TrainerController trainer;
  final HeartRateMonitor heartRate;
  final RideStore store;
  final RideExporter exporter;
  final SettingsStore settings;
  final Future<void> Function(bool) keepAwake;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  TrainerController get trainer => widget.trainer;

  late final _recorder = RideRecorder(
    trainer,
    widget.store,
    heartRate: widget.heartRate.bpm,
  );
  late final _trace = RideTrace(trainer);
  final _ftp = ValueNotifier<int?>(null);
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    widget.keepAwake(true);
    _loadFtp();
  }

  @override
  void dispose() {
    _recorder.dispose();
    _trace.dispose();
    _ftp.dispose();
    widget.keepAwake(false);
    super.dispose();
  }

  Future<void> _loadFtp() async {
    try {
      final watts = await widget.settings.readFtp();
      if (mounted) _ftp.value = watts;
    } catch (error) {
      debugPrint('Reading the FTP failed: $error');
    }
  }

  Future<void> _setFtp() async {
    final watts = await showDialog<int>(
      context: context,
      builder: (_) => FtpDialog(current: _ftp.value),
    );
    if (watts == null || !mounted) return;
    _ftp.value = watts;
    try {
      await widget.settings.writeFtp(watts);
    } catch (error) {
      debugPrint('Saving the FTP failed: $error');
    }
  }

  /// Ends the recording and asks what to do with it; the ride goes on.
  Future<void> _stopRecording() async {
    final ride = await _recorder.stop();
    if (ride == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(
          ride: ride,
          store: widget.store,
          exporter: widget.exporter,
          discardOnLeave: true,
        ),
      ),
    );
  }

  Future<void> _confirmEnd() async {
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End ride?'),
        content: Text(
          _recorder.recording.value
              ? 'You will be asked whether to save the recording.'
              : 'Nothing is being recorded.',
        ),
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
    if (end != true || !mounted || _ending) return;
    _ending = true;
    final ride = await _recorder.stop();
    await trainer.disconnect();
    if (mounted) Navigator.of(context).pop<Ride>(ride);
  }

  @override
  Widget build(BuildContext context) {
    final power = PowerPanel(
      power: trainer.power,
      averagePower: _trace.averagePower,
      ftp: _ftp,
      onSetFtp: _setFtp,
      heartRate: widget.heartRate,
    );
    final numbers = _Numbers(trainer: trainer);
    final slope = SlopePanel(trainer: trainer, trace: _trace);
    // At the bottom, within reach of a thumb, and apart from the slider.
    final buttons = _RecordButtons(
      trainer: trainer,
      recorder: _recorder,
      onStop: _stopRecording,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmEnd();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          // Shrinks rather than overflows with large system fonts.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: _Title(trainer: trainer, recorder: _recorder),
          ),
          leading: IconButton(
            tooltip: 'End ride',
            icon: const Icon(Icons.close),
            onPressed: _confirmEnd,
          ),
          actions: [
            ValueListenableBuilder(
              valueListenable: trainer.link,
              builder: (_, link, _) => Padding(
                padding: const EdgeInsets.only(right: 16),
                child: link == LinkState.connected
                    ? Icon(
                        Icons.bluetooth_connected,
                        color: Theme.of(context).colorScheme.primary,
                        semanticLabel: 'Connected',
                      )
                    : const Icon(
                        Icons.bluetooth_disabled,
                        semanticLabel: 'Not connected',
                      ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              _Status(trainer: trainer, recorder: _recorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: LayoutBuilder(
                    builder: (context, box) => box.maxWidth > box.maxHeight
                        ? Row(
                            spacing: 12,
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  spacing: 8,
                                  children: [
                                    Expanded(flex: 3, child: power),
                                    Expanded(child: numbers),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  spacing: 8,
                                  children: [
                                    Expanded(child: slope),
                                    buttons,
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            spacing: 12,
                            children: [
                              Expanded(flex: 4, child: power),
                              Expanded(child: numbers),
                              Expanded(flex: 5, child: slope),
                              buttons,
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What is going on, and for how long while recording.
class _Title extends StatelessWidget {
  const _Title({required this.trainer, required this.recorder});

  final TrainerController trainer;
  final RideRecorder recorder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        recorder.recording,
        trainer.paused,
        trainer.movingTime,
      ]),
      builder: (context, _) {
        if (!recorder.recording.value) return const Text('Slope ride');
        final time = formatDuration(trainer.movingTime.value);
        if (trainer.paused.value) return Text('Paused $time');
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(
              Icons.fiber_manual_record,
              size: 16,
              color: Theme.of(context).colorScheme.error,
            ),
            Text(
              'Recording $time',
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Record; then Pause; then, while paused, Resume or Stop. Stopping takes two
/// taps so that one stray touch cannot end a recording.
class _RecordButtons extends StatelessWidget {
  const _RecordButtons({
    required this.trainer,
    required this.recorder,
    required this.onStop,
  });

  final TrainerController trainer;
  final RideRecorder recorder;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        recorder.recording,
        trainer.paused,
        trainer.link,
      ]),
      builder: (context, _) {
        final Widget child;
        if (!recorder.recording.value) {
          child = FilledButton.icon(
            onPressed: trainer.link.value == LinkState.connected
                ? recorder.start
                : null,
            icon: const Icon(Icons.fiber_manual_record),
            label: const Text('Record'),
          );
        } else if (!trainer.paused.value) {
          child = FilledButton.tonalIcon(
            onPressed: () => trainer.paused.value = true,
            icon: const Icon(Icons.pause),
            label: const Text('Pause'),
          );
        } else {
          child = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => trainer.paused.value = false,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                ),
              ),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onStop,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop'),
                ),
              ),
            ],
          );
        }
        return SizedBox(height: 56, width: double.infinity, child: child);
      },
    );
  }
}

/// Connection trouble and other messages, only when there are any.
class _Status extends StatelessWidget {
  const _Status({required this.trainer, required this.recorder});

  final TrainerController trainer;
  final RideRecorder recorder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        trainer.link,
        trainer.problem,
        recorder.problem,
      ]),
      builder: (context, _) {
        final link = trainer.link.value;
        final problem = trainer.problem.value ?? recorder.problem.value;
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Expanded(
          child: _Metric<int?>(
            'Cadence',
            'rpm',
            trainer.cadence,
            (v) => v?.toString() ?? '–',
          ),
        ),
        Expanded(
          child: _Metric<double?>(
            'Speed',
            'km/h',
            trainer.speed,
            (v) => v == null ? '–' : v.toStringAsFixed(1),
          ),
        ),
        Expanded(
          child: _Metric<double>(
            'Distance',
            'km',
            trainer.distanceMeters,
            formatKm,
          ),
        ),
      ],
    );
  }
}

class _Metric<T> extends StatelessWidget {
  const _Metric(this.name, this.unit, this.value, this.format);

  final String name;
  final String unit;
  final ValueListenable<T> value;
  final String Function(T) format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: name,
      child: Column(
        children: [
          Expanded(
            child: FittedBox(
              child: RepaintBoundary(
                child: LiveText<T>(
                  value,
                  format,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          Text(unit, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
