import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';

/// Asks what is to become of the ride, and does it. Null when the rider would
/// rather carry on. Otherwise the ride ends, and [kept] is the saved ride, or
/// null when there is nothing to show: nobody pedaled, or it was thrown away.
Future<({Ride? kept})?> endRide(
  BuildContext context, {
  required RideRecorder recorder,
  required RideStore store,
  String? note,
}) async {
  final save = await _ask(context, recorder.hasRide, note);
  if (save == null || !context.mounted) return null;
  final ride = await recorder.stop();
  if (ride == null) return (kept: null);
  try {
    if (!save) {
      await store.delete(ride.id);
      return (kept: null);
    }
    await store.save(ride.id);
  } catch (error) {
    // It stays in History as not saved, to be saved or removed there.
    debugPrint('Ending the ride failed: $error');
    return (kept: null);
  }
  return (kept: Ride(ride.id, ride.samples, saved: true));
}

/// Whether to save; null to carry on riding.
Future<bool?> _ask(BuildContext context, bool hasRide, String? note) async {
  for (;;) {
    if (!context.mounted) return null;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(hasRide ? 'Save this ride?' : 'End ride?'),
        content: hasRide || note != null
            ? Text(
                [
                  if (hasRide) 'Saved rides are kept in History.',
                  ?note,
                ].join('\n\n'),
              )
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep riding'),
          ),
          if (hasRide)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Don't save"),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(hasRide ? 'Save' : 'End ride'),
          ),
        ],
      ),
    );
    if (save != false || !context.mounted) return save;
    // One stray tap must not lose a long ride.
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard ride?'),
        content: const Text('It cannot be brought back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (sure == true) return false;
  }
}
