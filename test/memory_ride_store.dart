import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_store.dart';

/// Rides kept in memory: real files never finish under a widget test's clock.
class MemoryRideStore implements RideStore {
  final samples = <String, List<RideSample>>{};
  Object? failure;

  @override
  Future<void> append(String id, RideSample sample) async {
    if (failure != null) throw failure!;
    (samples[id] ??= []).add(sample);
  }

  @override
  Future<List<Ride>> list() async =>
      [for (final entry in samples.entries) Ride(entry.key, entry.value)]
          .where((ride) => !ride.isEmpty)
          .toList()
        ..sort((a, b) => b.start.compareTo(a.start));

  @override
  Future<void> delete(String id) async => samples.remove(id);
}
