import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/tv/tv_secret.dart';

/// A TV on this computer: the service that wakes and the app that listens.
class _FakeTv {
  late HttpServer wake, ride;
  final asked = <String>[];
  final heard = <TvMessage>[];
  final sockets = <WebSocket>[];

  /// What it answers a phone that says hello with; null says nothing.
  List<String>? answers = ['welcome'];
  int goodbyes = 0;

  /// Everything a phone said while introducing itself, and the wakes it asked.
  final introductions = <Map<Object?, Object?>>[];
  final wakes = <Uri>[];

  /// Whether this TV signs its welcome with the right key.
  bool genuine = true;
  bool knowsThePhone = true;

  String get key => keyForTv('a' * 32, 'tv1');

  Future<void> start() async {
    wake = await HttpServer.bind('127.0.0.1', 0);
    wake.listen((request) {
      if (request.uri.path == '/nonce') {
        request.response
          ..write('tv1 n0nce')
          ..close();
        return;
      }
      asked.add(request.uri.path);
      if (request.uri.path == '/wake') wakes.add(request.uri);
      request.response
        ..write('mein-trainer-tv')
        ..close();
    });
    ride = await HttpServer.bind('127.0.0.1', 0);
    ride.transform(WebSocketTransformer()).listen((socket) {
      sockets.add(socket);
      String? theirs;
      void answer() {
        for (final word in answers ?? const <String>[]) {
          socket.add(
            jsonEncode({
              'is': word,
              if (word == 'welcome')
                'proof': genuine ? welcomeProof(key, theirs!) : 'made up',
            }),
          );
        }
      }

      if (answers != null) {
        socket.add(jsonEncode({'is': 'who', 'tv': 'tv1', 'nonce': 'abc'}));
      }
      socket.listen((text) {
        final json = jsonDecode(text as String) as Map;
        switch (json['is']) {
          case 'hi':
            introductions.add(json);
            theirs = json['nonce'] as String;
            if (knowsThePhone) {
              answer();
            } else {
              socket.add(jsonEncode({'is': 'new'}));
            }
          case 'key':
            introductions.add(json);
            answer();
          case 'bye':
            goodbyes++;
          default:
            heard.add(TvMessage.fromJson(json)!);
        }
      });
    });
  }

  void welcome() => sockets.single.add(
    jsonEncode({
      'is': 'welcome',
      'proof': welcomeProof(key, introductions.first['nonce'] as String),
    }),
  );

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
    final pairedTvs = <String>{};

    setUp(() async {
      kept = null;
      pairedTvs.clear();
      tv = _FakeTv();
      await tv.start();
      link = TvLink(
        remembered: () async => kept,
        remember: (address) async => kept = address,
        wakePort: tv.wake.port,
        ridePort: tv.ride.port,
        neighbours: () async => ['127.0.0.1'],
        identity: () async => (key: 'a' * 32, name: 'Pixel 10'),
        isPaired: (id) async => pairedTvs.contains(id),
        paired: (id) async => pairedTvs.add(id),
        answerWithin: const Duration(milliseconds: 400),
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

    test('stopping tells the TV to put the app away', () async {
      await link.show();
      link.stop();
      await _until(() => tv.goodbyes == 1);
      expect(link.status.value, TvStatus.off);
    });

    test('a TV that knows the phone never hears its key', () async {
      await link.show();
      final said = tv.introductions.single;
      expect(said['is'], 'hi');
      expect(said['name'], 'Pixel 10');
      expect(said['proof'], helloProof(tv.key, 'abc'));
      expect(jsonEncode(said), isNot(contains(tv.key)));
      expect(jsonEncode(said), isNot(contains('a' * 32)));
      expect(pairedTvs, {'tv1'});
    });

    test('a new TV is given a key made for it alone', () async {
      tv.knowsThePhone = false;
      await link.show();
      expect(link.status.value, TvStatus.connected);
      expect(tv.introductions.last, {'is': 'key', 'key': tv.key});
      expect(tv.key, isNot(keyForTv('a' * 32, 'tv2')));
      expect(pairedTvs, {'tv1'});
    });

    test('a TV that was paired is not given the key again', () async {
      pairedTvs.add('tv1');
      tv.knowsThePhone = false;
      await link.show();
      expect(link.status.value, TvStatus.refused);
      expect(tv.introductions.map((w) => w['is']), ['hi']);
    });

    test('a TV that cannot prove itself is told nothing of the ride', () async {
      tv.genuine = false;
      link.startRide(start);
      final shown = link.show();
      await shown;
      expect(link.status.value, TvStatus.outdated);
      expect(tv.heard, isEmpty);
    });

    test('the TV is switched on with a signature', () async {
      await link.show();
      expect(tv.wakes.single.queryParameters, {
        'n': 'n0nce',
        'p': wakeProof(tv.key, 'n0nce'),
      });
    });

    test('while the TV asks, nothing of the ride is told', () async {
      tv.answers = ['asking'];
      link.startRide(start);
      final shown = link.show();
      await _until(() => link.status.value == TvStatus.asking);
      expect(tv.heard, isEmpty);
      tv.welcome();
      await shown;
      expect(link.status.value, TvStatus.connected);
      await _until(() => tv.heard.whereType<TvRideStart>().isNotEmpty);
    });

    test('a TV that says no is not asked again by itself', () async {
      tv.answers = ['asking', 'no'];
      await link.show();
      expect(link.status.value, TvStatus.refused);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(tv.sockets, hasLength(1));
    });

    test('giving up while the TV asks takes the question away', () async {
      tv.answers = ['asking'];
      final shown = link.show();
      await _until(() => link.status.value == TvStatus.asking);
      link.stop();
      await shown;
      expect(link.status.value, TvStatus.off);
    });

    test('a TV that says nothing has an old app on it', () async {
      tv.answers = null;
      await link.show();
      expect(link.status.value, TvStatus.outdated);
    });

    test('a TV that drops out is not told to close', () async {
      await link.show();
      await _until(() => tv.sockets.length == 1);
      await tv.sockets.single.close();
      await _until(() => tv.sockets.length == 2);
      expect(tv.goodbyes, 0);
    });

    test('a TV on another network is reached by its address', () async {
      final far = TvLink(
        remembered: () async => null,
        remember: (address) async => kept = address,
        identity: () async => (key: 'a' * 32, name: 'Pixel 10'),
        isPaired: (_) async => false,
        paired: (_) async {},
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
        identity: () async => (key: 'a' * 32, name: 'Pixel 10'),
        isPaired: (_) async => false,
        paired: (_) async {},
        neighbours: () async => [],
      );
      await alone.show();
      expect(alone.status.value, TvStatus.notFound);
    });
  });

  group('the TV itself', () {
    late TvReceiver receiver;
    late Set<String> allowed;
    late int putAway;
    final sockets = <WebSocket>[];

    setUp(() async {
      allowed = {};
      putAway = 0;
      receiver = TvReceiver(
        port: 0,
        id: 'tv1',
        known: () async => allowed,
        keep: (key) async => allowed.add(key),
        closeApp: () async => putAway++,
      );
      await receiver.start();
    });

    tearDown(() async {
      for (final socket in sockets) {
        await socket.close();
      }
      sockets.clear();
      await receiver.close();
    });

    Future<(WebSocket, List<String>)> knock(String key) async {
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${receiver.boundPort}',
      );
      sockets.add(socket);
      final words = <String>[];
      socket.listen((text) {
        final said = jsonDecode(text as String) as Map;
        switch (said['is']) {
          case 'who':
            expect(said['tv'], 'tv1');
            socket.add(
              jsonEncode({
                'is': 'hi',
                'proof': helloProof(key, said['nonce'] as String),
                'nonce': 'mine',
                'name': 'Pixel 10',
              }),
            );
          case 'new':
            socket.add(jsonEncode({'is': 'key', 'key': key}));
          case 'welcome':
            expect(said['proof'], welcomeProof(key, 'mine'));
            words.add('welcome');
          case final word:
            words.add(word as String);
        }
      });
      return (socket, words);
    }

    test('asks about a phone it does not know, and keeps a yes', () async {
      final (_, words) = await knock('b' * 32);
      await _until(() => receiver.asking.value != null);
      expect(receiver.asking.value!.name, 'Pixel 10');
      expect(receiver.connected.value, isFalse);
      receiver.asking.value!.answer(true);
      await _until(() => words.contains('welcome'));
      expect(receiver.connected.value, isTrue);
      expect(allowed, {'b' * 32});
      expect(receiver.asking.value, isNull);
    });

    test('does not ask about a phone it knows', () async {
      allowed.add('b' * 32);
      final (_, words) = await knock('b' * 32);
      await _until(() => words.contains('welcome'));
      expect(words, ['welcome']);
    });

    test('a signature copied from another time lets nobody in', () async {
      allowed.add('b' * 32);
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${receiver.boundPort}',
      );
      sockets.add(socket);
      final words = <Object?>[];
      socket.listen((text) {
        words.add((jsonDecode(text as String) as Map)['is']);
      });
      socket.add(
        jsonEncode({
          'is': 'hi',
          'proof': helloProof('b' * 32, 'an older number'),
          'nonce': 'mine',
          'name': 'Pixel 10',
        }),
      );
      await _until(() => words.contains('new'));
      expect(words, isNot(contains('welcome')));
      expect(receiver.connected.value, isFalse);
    });

    test('a no lets nobody in', () async {
      final (_, words) = await knock('b' * 32);
      await _until(() => receiver.asking.value != null);
      receiver.asking.value!.answer(false);
      await _until(() => words.contains('no'));
      expect(receiver.connected.value, isFalse);
      expect(allowed, isEmpty);
    });

    test('the question goes away with the phone', () async {
      final (socket, _) = await knock('b' * 32);
      await _until(() => receiver.asking.value != null);
      await socket.close();
      await _until(() => receiver.asking.value == null);
    });

    test('a phone that is not let in is not heard', () async {
      final heard = <TvMessage>[];
      final listening = receiver.messages.listen(heard.add);
      addTearDown(listening.cancel);
      final (socket, _) = await knock('b' * 32);
      await _until(() => receiver.asking.value != null);
      socket
        ..add(jsonEncode(start.toJson()))
        ..add(jsonEncode({'is': 'bye'}));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(heard, isEmpty);
      expect(putAway, 0);
    });

    test('a phone that was let in can put the app away', () async {
      allowed.add('b' * 32);
      final (socket, words) = await knock('b' * 32);
      await _until(() => words.contains('welcome'));
      socket.add(jsonEncode({'is': 'bye'}));
      await _until(() => putAway == 1);
    });
  });
}
