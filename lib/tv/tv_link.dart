/// The phone's line to the TV: finds it on the home network, wakes it, and
/// tells it how the ride goes, locked. A ride never waits for any of this.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'tv_message.dart';
import 'tv_secret.dart';

enum TvStatus {
  off,
  looking,

  /// The TV does not know this phone yet and shows a code to type on it.
  needsCode,

  /// The TV did not let this phone in: the code was not typed in time, or the
  /// person said no.
  refused,

  /// The app on the TV is too old to talk to this one.
  outdated,
  connected,
  reconnecting,
  notFound,
}

/// How the TV took a code that was typed on the phone.
enum CodeResult {
  /// It fits. The TV and the phone now have a key.
  fits,

  /// It does not fit, and there are tries left.
  wrong,

  /// It does not fit, and that was the last try: the TV made a new code.
  newCode,

  /// What was typed cannot be a code.
  notACode,

  /// The TV is no longer asking for one.
  gone,
}

class TvLink {
  TvLink({
    required this.remembered,
    required this.remember,
    required this.name,
    required this.keyOf,
    required this.keep,
    this.listTvs,
    this.forgetTv,
    this.answerWithin = const Duration(seconds: 8),
    this.askFor = const Duration(seconds: 130),
    this.rounds = pairingRounds,
    this.wakePort = tvWakePort,
    this.ridePort = tvRidePort,
    Future<List<String>> Function()? neighbours,
    this.retryAfter = const Duration(seconds: 2),
  }) : _neighbours = neighbours ?? homeNetwork;

  /// A link to nothing: for what stands in for a TV.
  TvLink.offline()
    : this(
        remembered: () async => null,
        remember: (_) async {},
        name: () async => '',
        keyOf: (_) async => null,
        keep: (_, _) async {},
      );

  /// The address the TV had last time, and how to keep a new one.
  final Future<String?> Function() remembered;
  final Future<void> Function(String address) remember;

  /// What the TV is told to call this phone.
  final Future<String> Function() name;

  /// The key kept for the TV with this id, if the phone has been paired with
  /// it, and how to keep one.
  final Future<String?> Function(String tv) keyOf;
  final Future<void> Function(String tv, String key) keep;

  /// The TVs this phone is paired with, and how to let one go.
  final Future<List<String>> Function()? listTvs;
  final Future<void> Function(String tv)? forgetTv;

  /// How long the TV has to answer at all, and how long a person has to type
  /// the code.
  final Duration answerWithin;
  final Duration askFor;
  final int rounds;
  final int wakePort;
  final int ridePort;
  final Duration retryAfter;
  final Future<List<String>> Function() _neighbours;

  final status = ValueNotifier(TvStatus.off);

  /// How many tries the person has left to type the code.
  final triesLeft = ValueNotifier(3);

  String? _address;
  WebSocket? _socket;
  LockedLine? _line;
  String? _tv;

  /// What is still to be sent, in order. A message is locked before it goes,
  /// and that takes a moment.
  Future<void> _out = Future.value();

  /// A connection the TV has not let in yet.
  WebSocket? _knocking;

  /// Takes a code the person typed, while the TV waits for one.
  Future<CodeResult> Function(String text)? _typing;

  /// The ride in progress, told again to a TV that comes back.
  TvRideStart? _ride;

  /// How things stand while nobody rides, told again to a TV that comes back.
  TvHomeNow? _home;

  /// Counts up whenever the rider turns the TV on or off, so that whatever was
  /// still under way for the time before gives up.
  int _turn = 0;

  static Future<List<String>> homeNetwork() async {
    final found = <String>{};
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final parts = address.address.split('.');
        final first = int.parse(parts[0]), second = int.parse(parts[1]);
        final home =
            first == 10 ||
            (first == 192 && second == 168) ||
            (first == 172 && second >= 16 && second < 32);
        if (!home) continue;
        final net = parts.take(3).join('.');
        for (var i = 1; i < 255; i++) {
          found.add('$net.$i');
        }
      }
    }
    return found.toList();
  }

  Future<bool> _ask(String address, String path, Duration patience) async =>
      await _get(address, path, patience) == 'mein-trainer-tv';

  /// What the TV's service answers, or null if it does not.
  Future<String?> _get(String address, String path, Duration patience) async {
    final client = HttpClient()..connectionTimeout = patience;
    try {
      final request = await client.getUrl(
        Uri.parse('http://$address:$wakePort$path'),
      );
      final response = await request.close().timeout(patience);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(patience);
      return response.statusCode == 200 ? body : null;
    } on Exception {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Switches the TV on, which it only does for a phone it knows.
  Future<void> _wake(String address) async {
    const patience = Duration(seconds: 5);
    var path = '/wake';
    final said = (await _get(address, '/nonce', patience))?.split(' ');
    if (said != null && said.length == 2) {
      try {
        final key = await keyOf(said[0]);
        if (key != null) {
          path = '/wake?n=${said[1]}&p=${wakeProof(key, said[1])}';
        }
      } catch (error) {
        debugPrint('Signing for the TV failed: $error');
      }
    }
    await _get(address, path, patience);
  }

  Future<String?> _find(int turn) async {
    const patience = Duration(seconds: 2);
    String? known;
    try {
      known = await remembered();
    } catch (error) {
      debugPrint('Reading the TV address failed: $error');
    }
    if (known != null && await _ask(known, '/hello', patience)) return known;
    final all = await _neighbours();
    // A handful at a time, so that a phone is not asked for hundreds of
    // connections at once.
    for (var from = 0; from < all.length && turn == _turn; from += 48) {
      final some = all.skip(from).take(48).toList();
      final answers = await Future.wait([
        for (final a in some)
          _ask(a, '/hello', const Duration(milliseconds: 900)),
      ]);
      final at = answers.indexOf(true);
      if (at >= 0) return some[at];
    }
    return null;
  }

  /// Finds the TV, switches it on and connects.
  /// With [at], the TV is looked for only there: for a TV on another network
  /// than the phone's, which no search finds.
  Future<void> show({String? at}) async {
    final turn = ++_turn;
    status.value = TvStatus.looking;
    String? address;
    try {
      address = at == null
          ? await _find(turn)
          : await _ask(at, '/hello', const Duration(seconds: 4))
          ? at
          : null;
    } catch (error) {
      debugPrint('Looking for the TV failed: $error');
    }
    if (turn != _turn) return;
    if (address == null) {
      status.value = TvStatus.notFound;
      return;
    }
    _address = address;
    unawaited(remember(address).catchError((Object _) {}));
    await _wake(address);
    await _connect(turn);
  }

  Future<void> _connect(int turn) async {
    while (turn == _turn) {
      WebSocket? socket;
      try {
        final who = await name();
        socket = await WebSocket.connect('ws://$_address:$ridePort')
            .timeout(const Duration(seconds: 4));
        if (turn != _turn) {
          unawaited(socket.close());
          return;
        }
        _knocking = socket;
        final met = await _knock(socket, turn, who);
        _knocking = null;
        if (turn != _turn) {
          unawaited(socket.close());
          return;
        }
        switch (met.word) {
          case 'welcome':
            _socket = socket;
            _line = met.line;
            _tv = met.tv;
            status.value = TvStatus.connected;
            if (_home case final home?) _tell(home);
            if (_ride case final ride?) _tell(ride);
            return;
          case 'no':
            unawaited(socket.close());
            status.value = TvStatus.refused;
            return;
          case 'silence':
            unawaited(socket.close());
            status.value = TvStatus.outdated;
            return;
          default:
            status.value = TvStatus.reconnecting;
        }
      } on Exception {
        unawaited(socket?.close());
        if (turn != _turn) return;
        status.value = TvStatus.reconnecting;
      }
      await Future<void>.delayed(retryAfter);
    }
  }

  /// Says who this is and waits for the TV's word: `welcome`, `no`, `silence`
  /// if it says nothing at all, or `gone` if the line drops first. A TV that
  /// does not know the phone shows a code, and the person types it in
  /// [tryCode] before there is a word.
  Future<({String word, LockedLine? line, String? tv})> _knock(
    WebSocket socket,
    int turn,
    String who,
  ) {
    final answer = Completer<({String word, LockedLine? line, String? tv})>();
    LockedLine? line;
    String? tv;
    void settle(String word) {
      if (!answer.isCompleted) {
        answer.complete((word: word, line: line, tv: tv));
      }
    }

    var patience = Timer(answerWithin, () => settle('silence'));
    socket.pingInterval = const Duration(seconds: 3);
    final mine = randomHex();
    String? tvNonce, key, made;
    Completer<CodeResult>? trying;

    Future<void> hear(Map<Object?, Object?> said) async {
      switch (said) {
        case {
              'is': 'who',
              'tv': final String id,
              'nonce': final String theirs,
              'v': 2,
            }
            when tv == null:
          tv = id;
          tvNonce = theirs;
          key = await keyOf(id);
          if (answer.isCompleted || socket.readyState != WebSocket.open) return;
          socket.add(
            jsonEncode(
              key == null
                  ? {'is': 'new', 'nonce': mine, 'name': who}
                  : {
                      'is': 'hi',
                      'proof': helloProof(key!, theirs),
                      'nonce': mine,
                      'name': who,
                    },
            ),
          );
        case {'is': 'pair'} when tv != null:
          // Whatever key the phone had, the TV has none for it.
          key = null;
          patience.cancel();
          patience = Timer(askFor, () => settle('no'));
          triesLeft.value = 3;
          if (turn == _turn) status.value = TvStatus.needsCode;
          _typing = (text) async {
            final code = readCode(text);
            if (code == null) return CodeResult.notACode;
            if (trying != null && !trying!.isCompleted) return CodeResult.wrong;
            final theirs = tvNonce!;
            final id = tv!;
            final fresh = await pairingKey(
              code,
              id,
              theirs,
              mine,
              rounds: rounds,
            );
            if (answer.isCompleted || socket.readyState != WebSocket.open) {
              return CodeResult.gone;
            }
            made = fresh;
            final waiting = trying = Completer<CodeResult>();
            socket.add(
              jsonEncode({
                'is': 'try',
                'proof': pairProof(fresh, theirs, mine),
              }),
            );
            return waiting.future;
          };
        case {'is': 'wrong', 'left': final int left}:
          made = null;
          triesLeft.value = left > 0 ? left : 3;
          trying?.complete(left > 0 ? CodeResult.wrong : CodeResult.newCode);
        case {'is': 'no'}:
          settle('no');
        case {'is': 'welcome', 'proof': final String proof} when tv != null:
          final theirKey = made ?? key;
          if (theirKey == null ||
              !sameProof(proof, welcomeProof(theirKey, mine))) {
            return;
          }
          if (made != null) {
            try {
              await keep(tv!, made!);
            } catch (error) {
              debugPrint('Keeping the TV failed: $error');
            }
          }
          line = LockedLine(theirKey, tvNonce!, mine);
          trying?.complete(CodeResult.fits);
          settle('welcome');
      }
    }

    // One word at a time, in the order they came.
    var heard = Future<void>.value();
    socket.listen(
      (text) {
        if (answer.isCompleted || text is! String) return;
        final said = _words(text);
        if (said == null) return;
        heard = heard.then((_) => hear(said)).catchError((Object error) {
          debugPrint('Answering the TV failed: $error');
        });
      },
      onError: (Object _) {},
      onDone: () {
        settle('gone');
        if (turn != _turn || _socket != socket) return;
        _socket = null;
        _line = null;
        status.value = TvStatus.reconnecting;
        unawaited(_connect(turn));
      },
    );
    return answer.future.whenComplete(() {
      patience.cancel();
      _typing = null;
      final waiting = trying;
      if (waiting != null && !waiting.isCompleted) {
        waiting.complete(CodeResult.gone);
      }
    });
  }

  /// Hands the TV the code that was typed, while it shows one.
  Future<CodeResult> tryCode(String text) async =>
      await _typing?.call(text) ?? CodeResult.gone;

  static Map<Object?, Object?>? _words(String text) {
    try {
      final json = jsonDecode(text);
      return json is Map ? json : null;
    } on FormatException {
      return null;
    }
  }

  /// Lets go of the TV and closes the app on it. A connection that merely
  /// drops leaves the app open, to wait for the phone.
  void stop() {
    _turn++;
    _tell(const TvRideEnd());
    _send({'is': 'bye'});
    _closeWhenSent(_socket);
    unawaited(_knocking?.close());
    _socket = null;
    _line = null;
    _knocking = null;
    status.value = TvStatus.off;
  }

  /// The TVs this phone is paired with, as their ids.
  Future<List<String>> pairedTvs() async => await listTvs?.call() ?? const [];

  /// Forgets a TV: it is told to forget this phone too, if it can be
  /// reached, and a new code is needed to use it again.
  Future<void> forget(String tv) async {
    if (_tv == tv && _socket != null) {
      _send({'is': 'forget'});
      stop();
    }
    await forgetTv?.call(tv);
  }

  /// Tells the TV how close the rider is to riding. Safe to call often.
  void home(TvHomeNow now) {
    if (now == _home) return;
    _home = now;
    _tell(now);
  }

  void startRide(TvRideStart ride) {
    _ride = ride;
    _tell(ride);
    // Someone may have gone back to live television since the TV was
    // connected.
    final address = _address;
    if (address != null && status.value == TvStatus.connected) {
      unawaited(_wake(address));
    }
  }

  void update(TvRideNow now) => _tell(now);

  /// Ends the ride on the TV. The first word counts: a screen that closes
  /// afterwards does not take the summary away again.
  void endRide([TvRideEnd end = const TvRideEnd()]) {
    if (_ride == null) return;
    _ride = null;
    _tell(end);
  }

  void _tell(TvMessage message) => _send(message.toJson());

  void _send(Map<String, Object?> words) {
    final socket = _socket, line = _line;
    if (socket == null || line == null) return;
    _out = _out.then((_) async {
      try {
        if (socket.readyState == WebSocket.open) {
          socket.add(await line.lock(words));
        }
      } catch (error) {
        debugPrint('Telling the TV failed: $error');
      }
    });
  }

  /// Closes the line once everything asked for before has gone out.
  void _closeWhenSent(WebSocket? socket) {
    if (socket == null) return;
    _out = _out.then((_) => socket.close()).catchError((Object _) {});
  }
}
