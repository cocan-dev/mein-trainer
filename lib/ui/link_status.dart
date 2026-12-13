import 'package:material_ui/material_ui.dart';

import '../rides/ride_recorder.dart';
import '../trainer/trainer_controller.dart';

/// Connection trouble and other messages, only when there are any.
class LinkStatus extends StatelessWidget {
  const LinkStatus({super.key, required this.trainer, required this.recorder});

  final TrainerController trainer;
  final RideRecorder recorder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        trainer.link,
        trainer.reconnecting,
        trainer.problem,
        recorder.problem,
      ]),
      builder: (context, _) {
        final link = trainer.link.value;
        final searching = trainer.reconnecting.value;
        final problem = trainer.problem.value ?? recorder.problem.value;
        if (link == LinkState.connected && problem == null) {
          return const SizedBox.shrink();
        }
        return Material(
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            leading: searching ? const Icon(Icons.bluetooth_searching) : null,
            title: Text(
              searching
                  ? 'Trainer lost. Start pedaling: it connects again by itself.'
                  : link == LinkState.connecting
                  ? 'Connecting…'
                  : problem ?? 'Not connected.',
            ),
            trailing: link == LinkState.disconnected && !searching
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
