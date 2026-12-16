/// The phone's line to the TV: finds it on the home network, wakes it, and
/// tells it how the ride goes. A ride never waits for any of this.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'tv_message.dart';

enum TvStatus { off, looking, connected, reconnecting, notFound }

class TvLink {
  TvLink({
    required this.remembered,
    required this.remember,
    this.wakePort = tvWakePort,
    this.ridePort = tvRidePort,
    Future<List<String>> Function()? neighbours,
    this.retryAfter = const Duration(seconds: 2),
  }) : _neighbours = neighbours ?? homeNetwork;

  /// The address the TV had last time, and how to keep a new one.
  final Future<String?> Function() remembered;
  final Future<void> Function(String address) remember;
  final int wakePort;
  final int ridePort;
  final Duration retryAfter;
  final Future<List<String>> Function() _neighbours;

  final status = ValueNotifier(TvStatus.off);

  String? _address;
  WebSocket? _socket;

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

  Future<bool> _ask(String address, String path, Duration patience) async {
    final client = HttpClient()..connectionTimeout = patience;
    try {
      final request = await client.get(address, wakePort, path);
      final response = await request.close().timeout(patience);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(patience);
      return response.statusCode == 200 && body == 'mein-trainer-tv';
    } on Exception {
      return false;
    } finally {
      client.close(force: true);
    }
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
    await _ask(address, '/wake', const Duration(seconds: 5));
    await _connect(turn);
  }

  Future<void> _connect(int turn) async {
    while (turn == _turn) {
      try {
        final socket = await WebSocket.connect('ws://$_address:$ridePort')
            .timeout(const Duration(seconds: 4));
        if (turn != _turn) {
          unawaited(socket.close());
          return;
        }
        socket.pingInterval = const Duration(seconds: 3);
        _socket = socket;
        status.value = TvStatus.connected;
        if (_home case final home?) socket.add(jsonEncode(home.toJson()));
        if (_ride case final ride?) socket.add(jsonEncode(ride.toJson()));
        socket.listen(
          (_) {},
          onError: (Object _) {},
          onDone: () {
            if (turn != _turn || _socket != socket) return;
            _socket = null;
            status.value = TvStatus.reconnecting;
            unawaited(_connect(turn));
          },
        );
        return;
      } on Exception {
        if (turn != _turn) return;
        status.value = TvStatus.reconnecting;
        await Future<void>.delayed(retryAfter);
      }
    }
  }

  /// Lets go of the TV and closes the app on it. A connection that merely
  /// drops leaves the app open, to wait for the phone.
  void stop() {
    _turn++;
    _tell(const TvRideEnd());
    unawaited(_socket?.close());
    _socket = null;
    status.value = TvStatus.off;
    if (_address case final address?) {
      unawaited(_ask(address, '/close', const Duration(seconds: 5)));
    }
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
      unawaited(_ask(address, '/wake', const Duration(seconds: 5)));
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

  void _tell(TvMessage message) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    socket.add(jsonEncode(message.toJson()));
  }
}
