/// The phone's line to the TV: finds it on the home network, wakes it, and
/// tells it how the ride goes. A ride never waits for any of this.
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

  /// The TV does not know this phone yet and is asking whether to allow it.
  asking,

  /// The TV was asked and did not allow this phone.
  refused,

  /// The app on the TV is too old to talk to this one.
  outdated,
  connected,
  reconnecting,
  notFound,
}

/// Who a phone says it is. A TV that has once allowed [key] lets it in again
/// without asking; [name] is what the TV calls the phone when it does ask.
typedef TvIdentity = ({String key, String name});

class TvLink {
  TvLink({
    required this.remembered,
    required this.remember,
    required this.identity,
    required this.isPaired,
    required this.paired,
    this.answerWithin = const Duration(seconds: 8),
    this.askFor = const Duration(seconds: 75),
    this.wakePort = tvWakePort,
    this.ridePort = tvRidePort,
    Future<List<String>> Function()? neighbours,
    this.retryAfter = const Duration(seconds: 2),
  }) : _neighbours = neighbours ?? homeNetwork;

  /// The address the TV had last time, and how to keep a new one.
  final Future<String?> Function() remembered;
  final Future<void> Function(String address) remember;

  final Future<TvIdentity> Function() identity;

  /// Whether the TV with this id has let this phone in before, and how to keep
  /// that it has. Such a TV is never given the key again, however it asks.
  final Future<bool> Function(String tv) isPaired;
  final Future<void> Function(String tv) paired;

  /// How long the TV has to answer at all, and how long a person has to.
  final Duration answerWithin;
  final Duration askFor;
  final int wakePort;
  final int ridePort;
  final Duration retryAfter;
  final Future<List<String>> Function() _neighbours;

  final status = ValueNotifier(TvStatus.off);

  String? _address;
  WebSocket? _socket;

  /// A connection the TV has not said yes to yet.
  WebSocket? _knocking;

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
        final key = keyForTv((await identity()).key, said[0]);
        path = '/wake?n=${said[1]}&p=${wakeProof(key, said[1])}';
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
        final who = await identity();
        socket = await WebSocket.connect('ws://$_address:$ridePort')
            .timeout(const Duration(seconds: 4));
        if (turn != _turn) {
          unawaited(socket.close());
          return;
        }
        _knocking = socket;
        final word = await _knock(socket, turn, who);
        _knocking = null;
        if (turn != _turn) {
          unawaited(socket.close());
          return;
        }
        switch (word) {
          case 'welcome':
            _socket = socket;
            status.value = TvStatus.connected;
            if (_home case final home?) socket.add(jsonEncode(home.toJson()));
            if (_ride case final ride?) socket.add(jsonEncode(ride.toJson()));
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
  /// if it says nothing at all, or `gone` if the line drops first.
  Future<String> _knock(WebSocket socket, int turn, TvIdentity who) {
    final answer = Completer<String>();
    void settle(String word) {
      if (!answer.isCompleted) answer.complete(word);
    }

    var patience = Timer(answerWithin, () => settle('silence'));
    socket.pingInterval = const Duration(seconds: 3);
    final nonce = randomHex();
    String? tv, key;

    Future<void> hear(Map<Object?, Object?> said) async {
      switch (said) {
        case {'is': 'who', 'tv': final String id, 'nonce': final String theirs}
            when tv == null:
          tv = id;
          final mine = key = keyForTv(who.key, id);
          socket.add(
            jsonEncode({
              'is': 'hi',
              'proof': helloProof(mine, theirs),
              'nonce': nonce,
              'name': who.name,
            }),
          );
        case {'is': 'new'} when key != null:
          if (await isPaired(tv!)) return settle('no');
          if (answer.isCompleted || socket.readyState != WebSocket.open) return;
          socket.add(jsonEncode({'is': 'key', 'key': key}));
        case {'is': 'asking'}:
          patience.cancel();
          patience = Timer(askFor, () => settle('no'));
          if (turn == _turn) status.value = TvStatus.asking;
        case {'is': 'no'}:
          settle('no');
        case {'is': 'welcome', 'proof': final String proof}
            when key != null && sameProof(proof, welcomeProof(key!, nonce)):
          try {
            await paired(tv!);
          } catch (error) {
            debugPrint('Keeping the TV failed: $error');
          }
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
        status.value = TvStatus.reconnecting;
        unawaited(_connect(turn));
      },
    );
    return answer.future.whenComplete(() => patience.cancel());
  }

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
    unawaited(_socket?.close());
    unawaited(_knocking?.close());
    _socket = null;
    _knocking = null;
    status.value = TvStatus.off;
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
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    socket.add(jsonEncode(words));
  }
}
