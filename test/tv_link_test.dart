import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/routes/route_track.dart';
import 'package:mein_trainer/tv/tv_app.dart';
import 'package:mein_trainer/tv/tv_link.dart';
import 'package:mein_trainer/tv/tv_message.dart';
import 'package:mein_trainer/tv/tv_secret.dart';

/// Rounds of hashing for a code in these tests: few, so they are quick. The
/// phone and the TV must use the same number.
const _rounds = 50;

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 1500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

/// The service on a TV that answers also while the TV is off.
class _Wake {
  late HttpServer server;
  final asked = <String>[];
  final wakes = <Uri>[];

  Future<void> start() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((request) {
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
  }

  Future<void> close() => server.close(force: true);
}

/// What a TV keeps and does, for the receiver to use.
class _Tv {
  final keys = <String>{};
  final forgotten = <String>[];
  int putAway = 0;
  final heard = <TvMessage>[];

  late final TvReceiver receiver;

  Future<void> start({Duration askFor = const Duration(minutes: 2)}) async {
    receiver = TvReceiver(
      port: 0,
      id: 'tv1',
      known: () async => {...keys},
      keep: (key) async => keys.add(key),
      forget: (key) async {
        forgotten.add(key);
        keys.remove(key);
      },
      closeApp: () async => putAway++,
      askFor: askFor,
      rounds: _rounds,
    );
    await receiver.start();
    receiver.messages.listen(heard.add);
  }

  String get code => receiver.pairing.value!.code;
}

/// A phone speaking the words by hand, so a test can say what it wants.
class _Phone {
  _Phone(this.socket) {
    socket.listen((data) {
      if (data is! String) return;
      final said = jsonDecode(data) as Map;
      words.add(said);
      if (said['is'] == 'who') tvNonce = said['nonce'] as String;
    });
  }

  static Future<_Phone> connect(int port) async =>
      _Phone(await WebSocket.connect('ws://127.0.0.1:$port'));

  final WebSocket socket;
  final words = <Map>[];
  String tvNonce = '';
  LockedLine? line;
  static const mine = 'mine';

  List<String> get said => [for (final w in words) w['is'] as String];

  void hi(String key) => socket.add(
    jsonEncode({
      'is': 'hi',
      'proof': helloProof(key, tvNonce),
      'nonce': mine,
      'name': 'Pixel 10',
    }),
  );

  void asNew() =>
      socket.add(jsonEncode({'is': 'new', 'nonce': mine, 'name': 'Pixel 10'}));

  /// Types [code]: the key made from it, and the proof that it was made.
  Future<String> typeCode(String code) async {
    final key = await pairingKey(
      readCode(code)!,
      'tv1',
      tvNonce,
      mine,
      rounds: _rounds,
    );
    socket.add(
      jsonEncode({'is': 'try', 'proof': pairProof(key, tvNonce, mine)}),
    );
    return key;
  }

  void lockWith(String key) => line = LockedLine(key, tvNonce, mine);

  Future<void> say(Map<String, Object?> words) async =>
      socket.add(await line!.lock(words));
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

  group('the code', () {
    test('has 12 letters and numbers and shows in groups of four', () {
      final code = newCode();
      expect(code, matches(r'^[0-9A-HJKMNP-TV-Z]{12}$'));
      expect(showCode(code), matches(r'^(\w{4}-){2}\w{4}$'));
      expect(readCode(showCode(code)), code);
      expect(newCode(), isNot(newCode()));
    });

    test('is read however it was typed', () {
      expect(readCode('k7qm 2xd4 pw9r'), 'K7QM2XD4PW9R');
      expect(readCode('K7QM-2XD4-PW9R'), 'K7QM2XD4PW9R');
      // O reads as 0, I and L as 1.
      expect(readCode('O1IL-0000-0000'), '011100000000');
      expect(readCode('K7QM-2XD4'), isNull);
      expect(readCode('K7QM-2XD4-PW9R-X'), isNull);
      expect(readCode('U7QM-2XD4-PW9R'), isNull);
    });

    test(
      'makes the same key on both sides, and another for any change',
      () async {
        Future<String> make({
          String code = 'K7QM2XD4PW9R',
          String tv = 'tv1',
          String a = 'n1',
          String b = 'n2',
        }) => pairingKey(code, tv, a, b, rounds: _rounds);
        final key = await make();
        expect(key, matches(r'^[0-9a-f]{64}$'));
        expect(await make(), key);
        expect(await make(code: 'K7QM2XD4PW9S'), isNot(key));
        expect(await make(tv: 'tv2'), isNot(key));
        expect(await make(a: 'n3'), isNot(key));
        expect(await make(b: 'n3'), isNot(key));
      },
    );
  });

  group('the locked line', () {
    final key = 'ab' * 32;

    test('carries a message, and hides it', () async {
      final sender = LockedLine(key, 'tv', 'phone');
      final receiver = LockedLine(key, 'tv', 'phone');
      final frame = await sender.lock({'is': 'bye'});
      expect(utf8.decode(frame, allowMalformed: true), isNot(contains('bye')));
      expect(await receiver.unlock(frame), {'is': 'bye'});
    });

    test('is not read with another key or another meeting', () async {
      final frame = await LockedLine(key, 'tv', 'phone').lock({'is': 'bye'});
      expect(await LockedLine('cd' * 32, 'tv', 'phone').unlock(frame), isNull);
      expect(await LockedLine(key, 'tv', 'other').unlock(frame), isNull);
      expect(await LockedLine(key, 'other', 'phone').unlock(frame), isNull);
    });

    test('turns away what was changed, repeated or is too short', () async {
      final sender = LockedLine(key, 'tv', 'phone');
      final receiver = LockedLine(key, 'tv', 'phone');
      final first = await sender.lock({'n': 1});
      final second = await sender.lock({'n': 2});
      final changed = [...second]..[40] ^= 1;
      expect(await receiver.unlock(changed), isNull);
      expect(await receiver.unlock(second), {'n': 2});
      // The same one again, and one from before it.
      expect(await receiver.unlock(second), isNull);
      expect(await receiver.unlock(first), isNull);
      expect(await receiver.unlock([1, 2, 3]), isNull);
      expect(await receiver.unlock(const []), isNull);
    });
  });

  group('the phone meets a TV', () {
    late _Wake wake;
    late _Tv tv;
    late TvLink link;
    String? kept;
    late Map<String, String> phoneKeys;

    TvLink makeLink({Duration askFor = const Duration(seconds: 130)}) => TvLink(
      remembered: () async => kept,
      remember: (address) async => kept = address,
      wakePort: wake.server.port,
      ridePort: tv.receiver.boundPort,
      neighbours: () async => ['127.0.0.1'],
      name: () async => 'Pixel 10',
      keyOf: (id) async => phoneKeys[id],
      keep: (id, key) async => phoneKeys[id] = key,
      listTvs: () async => phoneKeys.keys.toList(),
      forgetTv: (id) async => phoneKeys.remove(id),
      answerWithin: const Duration(milliseconds: 600),
      askFor: askFor,
      rounds: _rounds,
      retryAfter: const Duration(milliseconds: 50),
    );

    setUp(() async {
      kept = null;
      phoneKeys = {};
      wake = _Wake();
      await wake.start();
      tv = _Tv();
      await tv.start();
      link = makeLink();
    });

    tearDown(() async {
      link.stop();
      await tv.receiver.close();
      await wake.close();
    });

    /// Shows the TV and types the code it shows.
    Future<CodeResult> pair({String? code}) async {
      final shown = link.show();
      await _until(
        () =>
            link.status.value == TvStatus.needsCode &&
            tv.receiver.pairing.value != null,
      );
      final result = await link.tryCode(code ?? tv.code);
      await shown;
      return result;
    }

    test('finds the TV, wakes it and remembers where it is', () async {
      await pair();
      expect(link.status.value, TvStatus.connected);
      expect(wake.asked, ['/hello', '/wake']);
      expect(kept, '127.0.0.1');
    });

    test('a new TV shows a code, and the right one pairs', () async {
      final shown = link.show();
      await _until(() => link.status.value == TvStatus.needsCode);
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            link.status.value == TvStatus.needsCode,
      );
      expect(tv.receiver.pairing.value!.name, 'Pixel 10');
      expect(tv.receiver.connected.value, isFalse);

      expect(await link.tryCode(tv.code), CodeResult.fits);
      await shown;
      expect(link.status.value, TvStatus.connected);
      expect(tv.receiver.connected.value, isTrue);
      expect(tv.receiver.pairing.value, isNull);
      // Both keep the same key, and the code is not in it.
      expect(phoneKeys.keys, ['tv1']);
      expect(tv.keys, {phoneKeys['tv1']});
      expect(phoneKeys['tv1'], matches(r'^[0-9a-f]{64}$'));
    });

    test('a wrong code is told how many tries are left', () async {
      final shown = link.show();
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            link.status.value == TvStatus.needsCode,
      );
      final code = tv.code;
      expect(await link.tryCode('AAAA-AAAA-AAAA'), CodeResult.wrong);
      expect(link.triesLeft.value, 2);
      expect(await link.tryCode('AAAA-AAAA-AAAB'), CodeResult.wrong);
      expect(link.triesLeft.value, 1);
      expect(link.status.value, TvStatus.needsCode);
      expect(tv.keys, isEmpty);
      expect(phoneKeys, isEmpty);
      // Not a code at all is not even sent.
      expect(await link.tryCode('hello'), CodeResult.notACode);
      expect(await link.tryCode(code), CodeResult.fits);
      await shown;
      expect(link.status.value, TvStatus.connected);
    });

    test(
      'three wrong tries bring a new code, and the old one is dead',
      () async {
        final shown = link.show();
        await _until(
          () =>
              tv.receiver.pairing.value != null &&
              link.status.value == TvStatus.needsCode,
        );
        final old = tv.code;
        expect(await link.tryCode('AAAA-AAAA-AAA1'), CodeResult.wrong);
        expect(await link.tryCode('AAAA-AAAA-AAA2'), CodeResult.wrong);
        expect(await link.tryCode('AAAA-AAAA-AAA3'), CodeResult.newCode);
        expect(link.triesLeft.value, 3);
        expect(tv.code, isNot(old));
        // The code that was on the screen before is no good any more.
        expect(await link.tryCode(old), CodeResult.wrong);
        expect(await link.tryCode(tv.code), CodeResult.fits);
        await shown;
        expect(link.status.value, TvStatus.connected);
      },
    );

    test('a TV that is known lets the phone in with no code', () async {
      await pair();
      link.stop();
      await _until(() => !tv.receiver.connected.value);
      expect(link.status.value, TvStatus.off);

      await link.show();
      expect(link.status.value, TvStatus.connected);
      expect(tv.receiver.pairing.value, isNull);
      expect(tv.receiver.connected.value, isTrue);
    });

    test('a TV that has forgotten the phone asks for a code again', () async {
      await pair();
      link.stop();
      tv.keys.clear();
      final shown = link.show();
      await _until(() => link.status.value == TvStatus.needsCode);
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            link.status.value == TvStatus.needsCode,
      );
      expect(await link.tryCode(tv.code), CodeResult.fits);
      await shown;
      expect(link.status.value, TvStatus.connected);
      expect(tv.keys, {phoneKeys['tv1']});
    });

    test('the ride reaches the TV, and only locked', () async {
      await pair();
      link.startRide(start);
      await _until(() => tv.heard.whereType<TvRideStart>().isNotEmpty);
      link.update(
        const TvRideNow(
          distance: 10,
          seconds: 3,
          speed: 20,
          paused: false,
          watts: 230,
        ),
      );
      await _until(() => tv.heard.whereType<TvRideNow>().isNotEmpty);
      expect(tv.heard.whereType<TvRideNow>().single.watts, 230);
    });

    test('a ride begun before the TV was there is shown on it', () async {
      link.startRide(start);
      await pair();
      await _until(() => tv.heard.whereType<TvRideStart>().isNotEmpty);
    });

    test('a TV that drops out is told about the ride again', () async {
      await pair();
      link.startRide(start);
      await _until(() => tv.heard.whereType<TvRideStart>().length == 1);
      // The line drops; the phone knocks again, with the key, and no code.
      await tv.receiver.dropPhone();
      await _until(() => tv.heard.whereType<TvRideStart>().length == 2);
      await _until(() => link.status.value == TvStatus.connected);
      expect(tv.receiver.pairing.value, isNull);
    });

    test('stopping tells the TV to put the app away', () async {
      await pair();
      link.stop();
      await _until(() => tv.putAway == 1);
      expect(link.status.value, TvStatus.off);
    });

    test(
      'the TV is switched on with a signature once there is a key',
      () async {
        await pair();
        expect(wake.wakes.single.query, '');
        link.stop();
        wake.wakes.clear();
        await link.show();
        expect(wake.wakes.single.queryParameters, {
          'n': 'n0nce',
          'p': wakeProof(phoneKeys['tv1']!, 'n0nce'),
        });
      },
    );

    test('someone cancelling on the TV is a no', () async {
      final shown = link.show();
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            link.status.value == TvStatus.needsCode,
      );
      tv.receiver.pairing.value!.cancel();
      await shown;
      expect(link.status.value, TvStatus.refused);
      expect(tv.receiver.pairing.value, isNull);
      expect(phoneKeys, isEmpty);
    });

    test('a code that nobody types in time is a no', () async {
      link.stop();
      await tv.receiver.close();
      tv = _Tv();
      await tv.start(askFor: const Duration(milliseconds: 300));
      link = makeLink();
      await link.show();
      expect(link.status.value, TvStatus.refused);
      expect(tv.receiver.pairing.value, isNull);
    });

    test('giving up while the TV shows a code takes the code away', () async {
      final shown = link.show();
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            link.status.value == TvStatus.needsCode,
      );
      link.stop();
      await shown;
      expect(link.status.value, TvStatus.off);
      await _until(() => tv.receiver.pairing.value == null);
      expect(
        await link.tryCode(tv.receiver.pairing.value?.code ?? 'x'),
        CodeResult.gone,
      );
    });

    test('forgetting a TV tells it, and a new code is needed', () async {
      await pair();
      final key = phoneKeys['tv1']!;
      await link.forget('tv1');
      expect(phoneKeys, isEmpty);
      await _until(() => tv.forgotten.contains(key));
      expect(tv.keys, isEmpty);
      expect(link.status.value, TvStatus.off);
      expect(await link.pairedTvs(), isEmpty);
    });

    test('a TV with an old app says nothing the phone knows', () async {
      final old = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => old.close(force: true));
      old.transform(WebSocketTransformer()).listen((socket) {
        socket.add(jsonEncode({'is': 'who', 'tv': 'tv1', 'nonce': 'abc'}));
      });
      final other = TvLink(
        remembered: () async => null,
        remember: (_) async {},
        name: () async => 'Pixel 10',
        keyOf: (_) async => null,
        keep: (_, _) async {},
        wakePort: wake.server.port,
        ridePort: old.port,
        neighbours: () async => ['127.0.0.1'],
        answerWithin: const Duration(milliseconds: 300),
      );
      addTearDown(other.stop);
      await other.show();
      expect(other.status.value, TvStatus.outdated);
    });

    test('a TV on another network is reached by its address', () async {
      final far = TvLink(
        remembered: () async => null,
        remember: (address) async => kept = address,
        name: () async => 'Pixel 10',
        keyOf: (id) async => phoneKeys[id],
        keep: (id, key) async => phoneKeys[id] = key,
        wakePort: wake.server.port,
        ridePort: tv.receiver.boundPort,
        neighbours: () async => [],
        rounds: _rounds,
      );
      addTearDown(far.stop);
      final shown = far.show(at: '127.0.0.1');
      await _until(
        () =>
            tv.receiver.pairing.value != null &&
            far.status.value == TvStatus.needsCode,
      );
      expect(await far.tryCode(tv.code), CodeResult.fits);
      await shown;
      expect(far.status.value, TvStatus.connected);
      expect(kept, '127.0.0.1');
    });

    test('no TV on the network is said so', () async {
      final alone = TvLink.offline();
      await alone.show();
      expect(alone.status.value, TvStatus.notFound);
    });
  });

  group('the TV itself', () {
    late _Tv tv;
    final phones = <_Phone>[];

    setUp(() async {
      tv = _Tv();
      await tv.start();
      phones.clear();
    });

    tearDown(() async {
      for (final phone in phones) {
        await phone.socket.close();
      }
      await tv.receiver.close();
    });

    Future<_Phone> meet() async {
      final phone = await _Phone.connect(tv.receiver.boundPort);
      phones.add(phone);
      await _until(() => phone.said.contains('who'));
      return phone;
    }

    /// A phone that has been let in with a key the TV has kept.
    Future<(_Phone, String)> letIn() async {
      final key = 'b' * 64;
      tv.keys.add(key);
      final phone = await meet();
      phone.hi(key);
      await _until(() => phone.said.contains('welcome'));
      phone.lockWith(key);
      return (phone, key);
    }

    test('lets in a phone whose key it has, with its own proof', () async {
      final (phone, key) = await letIn();
      expect(phone.words.last['proof'], welcomeProof(key, _Phone.mine));
      expect(tv.receiver.connected.value, isTrue);
      expect(tv.receiver.pairing.value, isNull);
    });

    test(
      'shows a code for a phone it does not know, and pairs on it',
      () async {
        final phone = await meet();
        phone.asNew();
        await _until(() => phone.said.contains('pair'));
        expect(tv.receiver.pairing.value!.name, 'Pixel 10');
        expect(tv.code, matches(r'^(\w{4}-){2}\w{4}$'));
        expect(tv.receiver.connected.value, isFalse);

        final key = await phone.typeCode(tv.code);
        await _until(() => phone.said.contains('welcome'));
        expect(phone.words.last['proof'], welcomeProof(key, _Phone.mine));
        expect(tv.keys, {key});
        expect(tv.receiver.pairing.value, isNull);
        expect(tv.receiver.connected.value, isTrue);
      },
    );

    test('shows a code for a key it never made', () async {
      final phone = await meet();
      phone.hi('c' * 64);
      await _until(() => phone.said.contains('pair'));
      expect(phone.said, isNot(contains('welcome')));
      expect(tv.receiver.connected.value, isFalse);
    });

    test('puts up with three wrong codes, then makes a new one', () async {
      final phone = await meet();
      phone.asNew();
      await _until(() => phone.said.contains('pair'));
      final old = tv.code;
      for (final left in [2, 1, 0]) {
        final before = phone.words.length;
        await phone.typeCode('AAAA-AAAA-AAA$left');
        await _until(() => phone.words.length > before);
        expect(phone.words.last, {'is': 'wrong', 'left': left});
      }
      expect(tv.code, isNot(old));
      expect(tv.keys, isEmpty);
      expect(phone.said, isNot(contains('welcome')));
    });

    test('lets a code work once', () async {
      final phone = await meet();
      phone.asNew();
      await _until(() => phone.said.contains('pair'));
      final code = tv.code;
      await phone.typeCode(code);
      await _until(() => phone.said.contains('welcome'));

      // Someone who saw the screen and tries it on another connection.
      final other = await meet();
      other.asNew();
      await _until(() => other.said.contains('pair'));
      expect(tv.code, isNot(code));
      await other.typeCode(code);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(other.said, isNot(contains('welcome')));
      expect(tv.keys, hasLength(1));
    });

    test('says no when the code is cancelled', () async {
      final phone = await meet();
      phone.asNew();
      await _until(() => phone.said.contains('pair'));
      tv.receiver.pairing.value!.cancel();
      await _until(() => phone.said.contains('no'));
      expect(tv.receiver.pairing.value, isNull);
    });

    test(
      'the newest phone takes the code, and the old one is let go',
      () async {
        final first = await meet();
        first.asNew();
        await _until(() => first.said.contains('pair'));
        final second = await meet();
        second.asNew();
        await _until(() => second.said.contains('pair'));
        await _until(() => first.socket.closeCode != null);
        expect(tv.receiver.pairing.value, isNotNull);
      },
    );

    test('takes the code away with the phone', () async {
      final phone = await meet();
      phone.asNew();
      await _until(() => tv.receiver.pairing.value != null);
      await phone.socket.close();
      await _until(() => tv.receiver.pairing.value == null);
    });

    test('hears a phone that is let in only when it speaks locked', () async {
      final (phone, _) = await letIn();
      // Plain words, as the phone used to say them, are not heard.
      phone.socket.add(jsonEncode(start.toJson()));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(tv.heard, isEmpty);

      await phone.say(start.toJson());
      await _until(() => tv.heard.length == 1);
      expect(tv.heard.single, isA<TvRideStart>());
    });

    test('does not hear a message played again', () async {
      final (phone, _) = await letIn();
      final frame = await phone.line!.lock(start.toJson());
      phone.socket
        ..add(frame)
        ..add(frame);
      await _until(() => tv.heard.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(tv.heard, hasLength(1));
    });

    test('does not hear what was locked with another key', () async {
      final (phone, _) = await letIn();
      phone.socket.add(
        await LockedLine(
          'd' * 64,
          phone.tvNonce,
          _Phone.mine,
        ).lock(start.toJson()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(tv.heard, isEmpty);
    });

    test('does not hear a phone that is not let in', () async {
      final phone = await meet();
      phone.asNew();
      await _until(() => phone.said.contains('pair'));
      phone.lockWith('e' * 64);
      await phone.say(start.toJson());
      await phone.say({'is': 'bye'});
      phone.socket.add(jsonEncode({'is': 'bye'}));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(tv.heard, isEmpty);
      expect(tv.putAway, 0);
    });

    test('a phone that was let in can put the app away', () async {
      final (phone, _) = await letIn();
      await phone.say({'is': 'bye'});
      await _until(() => tv.putAway == 1);
    });

    test('a phone that was let in can make the TV forget it', () async {
      final (phone, key) = await letIn();
      await phone.say({'is': 'forget'});
      await _until(() => tv.forgotten.contains(key));
      expect(tv.keys, isEmpty);
    });

    test('a signature copied from another meeting lets nobody in', () async {
      final key = 'b' * 64;
      tv.keys.add(key);
      final phone = await meet();
      phone.socket.add(
        jsonEncode({
          'is': 'hi',
          'proof': helloProof(key, 'an older number'),
          'nonce': _Phone.mine,
          'name': 'Pixel 10',
        }),
      );
      await _until(() => phone.said.contains('pair'));
      expect(phone.said, isNot(contains('welcome')));
      expect(tv.receiver.connected.value, isFalse);
    });
  });
}
