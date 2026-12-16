import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';

/// A TV on this computer: the service that wakes and the app that listens.
class _FakeTv {
  late HttpServer wake, ride;
  final asked = <String>[];
  final heard = <TvMessage>[];
  final sockets = <WebSocket>[];

  Future<void> start() async {
    wake = await HttpServer.bind('127.0.0.1', 0);
    wake.listen((request) {
      asked.add(request.uri.path);
      request.response
        ..write('mein-trainer-tv')
        ..close();
    });
    ride = await HttpServer.bind('127.0.0.1', 0);
    ride.transform(WebSocketTransformer()).listen((socket) {
      sockets.add(socket);
      socket.listen(
        (text) => heard.add(TvMessage.fromJson(jsonDecode(text as String))!),
      );
    });
  }

  Future<void> close() async {
    for (final socket in sockets) {
      await socket.close();
    }
    await wake.close(force: true);
    await ride.close(force: true);
  }
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

void main() {
  final start = TvRideStart.of(
    'Test climb',
    RouteTrack.demoClimb(),
    rider: 'w-climber',
    jersey: 0xff27936d,
  );

  test('messages survive the trip', () {
    final back = TvMessage.fromJson(
      jsonDecode(jsonEncode(start.toJson())),
    ) as TvRideStart;
    expect(back.name, 'Test climb');
    expect(back.track!.length, closeTo(RouteTrack.demoClimb().length, 1));
    const now = TvRideNow(
      distance: 1234.5,
      seconds: 300,
      speed: 17,
      paused: false,
      watts: 231,
      others: [
        (
          look: 'w-sprinter',
          jersey: 1,
          lane: 0.9,
          tag: 'Lea',
          faded: false,
          distance: 1300.0,
          speed: 24,
        ),
      ],
    );
    final heard =
        TvMessage.fromJson(jsonDecode(jsonEncode(now.toJson()))) as TvRideNow;
    expect(heard.watts, 231);
    expect(heard.heart, isNull);
    expect(heard.others.single.tag, 'Lea');
  });

  test('nonsense is not a message', () {
    for (final json in <Object?>[
      null,
      7,
      {'is': 'dance'},
      {'is': 'now', 'distance': 'far'},
      {
        'is': 'start',
        'spacing': 10,
        'elevations': [1],
        'headings': [1],
      },
    ]) {
      expect(TvMessage.fromJson(json), isNull, reason: '$json');
    }
  });

  group('the link', () {
    late _FakeTv tv;
    late TvLink link;
    String? kept;

    setUp(() async {
      kept = null;
      tv = _FakeTv();
      await tv.start();
      link = TvLink(
        remembered: () async => kept,
        remember: (address) async => kept = address,
        wakePort: tv.wake.port,
        ridePort: tv.ride.port,
        neighbours: () async => ['127.0.0.1'],
        retryAfter: const Duration(milliseconds: 50),
      );
    });

    tearDown(() async {
      link.stop();
      await tv.close();
    });

    test('finds the TV, wakes it and remembers where it is', () async {
      await link.show();
      expect(link.status.value, TvStatus.connected);
      expect(tv.asked, ['/hello', '/wake']);
      expect(kept, '127.0.0.1');
    });

    test('a ride begun before the TV was there is shown on it', () async {
      link.startRide(start);
      await link.show();
      await _until(() => tv.heard.whereType<TvRideStart>().isNotEmpty);
    });

    test('a TV that drops out is told about the ride again', () async {
      link.startRide(start);
      await link.show();
      await _until(() => tv.heard.length == 1);
      await tv.sockets.single.close();
      await _until(() => tv.heard.whereType<TvRideStart>().length == 2);
      await _until(() => link.status.value == TvStatus.connected);
    });

    test('stopping closes the app on the TV', () async {
      await link.show();
      link.stop();
      await _until(() => tv.asked.contains('/close'));
      expect(link.status.value, TvStatus.off);
    });

    test('a TV that drops out is not told to close', () async {
      await link.show();
      await _until(() => tv.sockets.length == 1);
      await tv.sockets.single.close();
      await _until(() => tv.sockets.length == 2);
      expect(tv.asked, isNot(contains('/close')));
    });

    test('a TV on another network is reached by its address', () async {
      final far = TvLink(
        remembered: () async => null,
        remember: (address) async => kept = address,
        wakePort: tv.wake.port,
        ridePort: tv.ride.port,
        neighbours: () async => [],
      );
      addTearDown(far.stop);
      await far.show(at: '127.0.0.1');
      expect(far.status.value, TvStatus.connected);
      expect(kept, '127.0.0.1');
    });

    test('no TV on the network is said so', () async {
      final alone = TvLink(
        remembered: () async => null,
        remember: (_) async {},
        neighbours: () async => [],
      );
      await alone.show();
      expect(alone.status.value, TvStatus.notFound);
    });
  });
}
