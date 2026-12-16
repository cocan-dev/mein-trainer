import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/rides/ride.dart';
import 'package:mein_trainer/rides/ride_store.dart';

import 'ride_samples.dart';

void main() {
  late Directory directory;
  late FileRideStore store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('rides');
    store = FileRideStore(() async => directory);
  });

  tearDown(() => directory.deleteSync(recursive: true));

  test('reads back what was written', () async {
    await store.append('a', sample(0));
    await store.append('a', sample(1, watts: null, afterPause: true));

    final ride = (await store.list()).single;

    expect(ride.id, 'a');
    expect(ride.samples.first.powerW, 200);
    expect(ride.samples.first.cadenceRpm, 90);
    expect(ride.samples.first.slopePercent, 2.5);
    expect(ride.samples.last.powerW, isNull);
    expect(ride.samples.last.afterPause, isTrue);
    expect(ride.start, rideStart);
  });

  test('marks a recording as not saved until it is kept', () async {
    await store.append('a', sample(0));
    expect((await store.list()).single.saved, isFalse);

    await store.save('a');

    final ride = (await store.list()).single;
    expect(ride.saved, isTrue);
    expect(ride.samples, hasLength(1));
  });

  test('keeps the ride when the last line was cut off', () async {
    await store.append('a', sample(0));
    await store.append('a', sample(1));
    File('${directory.path}/a.part')
        .writeAsStringSync('1796', mode: FileMode.append);

    expect((await store.list()).single.samples, hasLength(2));
  });

  test('lists the newest ride first and deletes', () async {
    await store.append('old', sample(0));
    await store.append('new', sample(100));
    await store.append('nobody pedaled', still(0));

    expect((await store.list()).map((r) => r.id), ['new', 'old']);

    await store.delete('new');
    expect((await store.list()).map((r) => r.id), ['old']);
  });

  test('keeps what a ride was, and forgets it with the ride', () async {
    await store.append('a', sample(0));
    expect((await store.list()).single.label, isNull);

    await store.label('a', (kind: RideKind.route, name: 'Milan–San Remo'));
    await store.save('a');

    final ride = (await store.list()).single;
    expect(ride.label, (kind: RideKind.route, name: 'Milan–San Remo'));

    await store.delete('a');
    expect(directory.listSync(), isEmpty);
  });

  test('keeps the heart rate and still reads rides without it', () {
    final withRate = decodeSamples(encodeSample(sample(0, bpm: 142)));
    final old = decodeSamples('1000,200,90,30.00,5.00,0.0,0\n');

    expect(withRate.single.heartRateBpm, 142);
    expect(old.single.heartRateBpm, isNull);
    expect(old.single.powerW, 200);
  });
}
