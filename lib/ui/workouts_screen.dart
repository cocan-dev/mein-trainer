import 'package:material_ui/material_ui.dart';

import '../settings/settings_store.dart';
import '../workouts/workout.dart';
import 'ftp_dialog.dart';
import 'ride_library.dart';
import 'workout_chart.dart';

/// The Workouts tab: the fitness test and the ready-made workouts.
class WorkoutsScreen extends StatelessWidget {
  const WorkoutsScreen({
    super.key,
    required this.library,
    required this.settings,
    required this.onStart,
  });

  final RideLibrary library;
  final SettingsStore settings;
  final void Function(Workout) onStart;

  Future<void> _open(BuildContext context, Workout workout) async {
    final start = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _WorkoutSheet(workout, library, settings),
    );
    if (start == true) onStart(workout);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Workouts')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final workout in [...workouts, rampTest])
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(context, workout),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workout.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              _length(workout),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Expanded(flex: 2, child: WorkoutChart(workout)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The test ends when the rider does, so it has no length to show.
String _length(Workout workout) =>
    workout.isTest ? 'Finds your FTP' : '${workout.duration.inMinutes} min';

/// What a workout is like, and the button that starts it.
class _WorkoutSheet extends StatelessWidget {
  const _WorkoutSheet(this.workout, this.library, this.settings);

  final Workout workout;
  final RideLibrary library;
  final SettingsStore settings;

  Future<void> _setFtp(BuildContext context) async {
    final watts = await showDialog<int>(
      context: context,
      builder: (_) => const FtpDialog(),
    );
    if (watts == null) return;
    try {
      await settings.writeFtp(watts);
    } catch (error) {
      debugPrint('Saving the FTP failed: $error');
    }
    await library.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: ListenableBuilder(
          listenable: library,
          builder: (context, _) {
            // The targets are shares of the FTP; only the test goes without.
            final needsFtp = !workout.isTest && library.ftp == null;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(workout.name, style: theme.textTheme.titleLarge),
                Text('${_length(workout)}. ${workout.about}'),
                WorkoutChart(workout, height: 90),
                if (needsFtp) ...[
                  const Text(
                    'Workouts are built on your FTP. Enter it, or find it with '
                    'the fitness test.',
                  ),
                  OutlinedButton(
                    onPressed: () => _setFtp(context),
                    child: const Text('Enter my FTP'),
                  ),
                ],
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: needsFtp
                        ? null
                        : () => Navigator.pop(context, true),
                    child: const Text('Start'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
