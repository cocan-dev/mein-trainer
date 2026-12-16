import 'package:material_ui/material_ui.dart';

import '../rides/ride.dart';
import '../rides/ride_recorder.dart';
import '../rides/ride_store.dart';
import 'format.dart';

/// Asks what is to become of the ride, and does it. Null when the rider would
/// rather carry on. Otherwise the ride ends, and [kept] is the saved ride, or
/// null when there is nothing to show: nobody pedaled, or it was thrown away.
Future<({Ride? kept})?> endRide(
  BuildContext context, {
  required RideRecorder recorder,
  required RideStore store,
  String? note,
}) async {
  final save = await _ask(context, recorder.soFar, note);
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
  return (kept: Ride(ride.id, ride.samples, saved: true, label: ride.label));
}

/// Whether to save; null to carry on riding.
Future<bool?> _ask(BuildContext context, Ride? ride, String? note) =>
    showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _EndSheet(ride: ride, note: note),
    );

/// The one question at the end of a ride, with buttons big enough for tired
/// hands. The one that deletes the ride stands apart from the others.
class _EndSheet extends StatelessWidget {
  const _EndSheet({required this.ride, this.note});

  /// Null when nobody has pedaled yet.
  final Ride? ride;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ride = this.ride;
    final quiet = theme.textTheme.bodyLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final watts = ride?.averagePowerW;
    const big = Size.fromHeight(64);
    const label = TextStyle(
      fontFamily: 'Outfit',
      fontSize: 19,
      fontWeight: FontWeight.w600,
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ride != null ? 'Save this ride?' : 'End ride?',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (ride != null && !ride.isEmpty) ...[
              const SizedBox(height: 6),
              Text(
                [
                  formatLength(ride.movingTime),
                  '${(ride.distanceM / 1000).toStringAsFixed(1)} km',
                  if (watts != null) '$watts W average',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: quiet,
              ),
            ],
            if (note != null) ...[
              const SizedBox(height: 12),
              Text(note!, textAlign: TextAlign.center, style: quiet),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: big, textStyle: label),
              onPressed: () => Navigator.pop(context, true),
              child: Text(ride != null ? 'Save ride' : 'End ride'),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: big, textStyle: label),
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep riding'),
            ),
            if (ride != null) ...[
              const SizedBox(height: 40),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  foregroundColor: const Color(0xffff9a9a),
                ),
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Don't save (deletes the ride)"),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
