import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_store.dart';

/// Rides kept in memory: real files never finish under a widget test's clock.
class MemoryRideStore implements RideStore {
  final samples = <String, List<RideSample>>{};
  final unsaved = <String>{};
  final labels = <String, RideLabel>{};

  @override
  Future<void> label(String id, RideLabel label) async => labels[id] = label;
  Object? failure;

  @override
  Future<void> append(String id, RideSample sample) async {
    if (failure != null) throw failure!;
    if (!samples.containsKey(id)) unsaved.add(id);
    (samples[id] ??= []).add(sample);
  }

  @override
  Future<void> save(String id) async => unsaved.remove(id);

  @override
  Future<List<Ride>> list() async =>
      [
          for (final entry in samples.entries)
            Ride(
              entry.key,
              entry.value,
              saved: !unsaved.contains(entry.key),
              label: labels[entry.key],
            ),
        ].where((ride) => !ride.isEmpty).toList()
        ..sort((a, b) => b.start.compareTo(a.start));

  @override
  Future<void> delete(String id) async => samples.remove(id);
}
