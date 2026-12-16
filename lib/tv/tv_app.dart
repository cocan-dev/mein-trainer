/// The app on the TV. It waits for a phone to tell it about a ride, and draws
/// that ride. It has nothing to press.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../routes/race.dart';
import '../routes/route_track.dart';
import '../ui/ride_art.dart';
import '../ui/rider_art.dart';
import '../ui/route_view.dart';
import 'tv_home.dart';
import 'tv_message.dart';
import 'tv_question.dart';
import 'tv_ride_view.dart';
import 'tv_secret.dart';

/// A phone the TV does not know, waiting to hear whether it may come in.
class TvAsk {
  TvAsk(this.name, this.answer);

  final String name;
  final void Function(bool allowed) answer;
}

/// Takes the phone's messages off the network. A phone is heard only once it
/// has been allowed, with the remote, on this TV.
class TvReceiver {
  TvReceiver({
    required this.id,
    required this.known,
    required this.keep,
    this.closeApp,
    this.port = tvRidePort,
    this.askFor = const Duration(seconds: 60),
  });

  /// What this TV calls itself, so a phone knows which key to use with it.
  final String id;

  /// The phones allowed before, by their keys, and how to add one.
  final Future<Set<String>> Function() known;
  final Future<void> Function(String key) keep;

  /// Puts the app away, when the phone says the riding is over.
  final Future<void> Function()? closeApp;

  /// How long the question stays up.
  final Duration askFor;
  final int port;
  final _messages = StreamController<TvMessage>.broadcast();
  final connected = ValueNotifier(false);

  /// The question on screen, if there is one.
  final asking = ValueNotifier<TvAsk?>(null);
  HttpServer? _server;
  WebSocket? _phone;

  /// Who [asking] is about.
  ({WebSocket socket, String key, String nonce, Timer timer})? _stranger;

  Stream<TvMessage> get messages => _messages.stream;

  int get boundPort => _server!.port;

  Future<void> start() async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server = server;
    server.listen((request) async {
      if (!WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = HttpStatus.badRequest;
        unawaited(request.response.close());
        return;
      }
      _meet(await WebSocketTransformer.upgrade(request));
    });
  }

  void _meet(WebSocket socket) {
    socket.pingInterval = const Duration(seconds: 3);
    var saidHello = false;
    final nonce = randomHex();
    // What the phone signed and asks to be answered with, once it has spoken.
    ({String proof, String nonce, String name})? hi;
    socket.add(jsonEncode({'is': 'who', 'tv': id, 'nonce': nonce}));
    final patience = Timer(const Duration(seconds: 10), socket.close);
    socket.listen(
      (text) {
        if (text is! String) return;
        Object? json;
        try {
          json = jsonDecode(text);
        } on FormatException {
          return;
        }
        if (!saidHello) {
          switch (json) {
            case {
                  'is': 'hi',
                  'proof': final String proof,
                  'nonce': final String theirs,
                  'name': final String name,
                }
                when hi == null:
              hi = (proof: proof, nonce: theirs, name: name);
              unawaited(
                _recognise(socket, nonce, hi!, () {
                  saidHello = true;
                  patience.cancel();
                }),
              );
            case {'is': 'key', 'key': final String key}
                when hi != null &&
                    key.length >= 16 &&
                    key.length <= 128 &&
                    sameProof(helloProof(key, nonce), hi!.proof):
              saidHello = true;
              patience.cancel();
              _ask(socket, key, hi!);
          }
          return;
        }
        if (_phone != socket) return;
        if (json case {'is': 'bye'}) {
          unawaited(closeApp?.call());
        } else if (TvMessage.fromJson(json) case final message?) {
          _messages.add(message);
        }
      },
      onError: (Object _) {},
      onDone: () {
        patience.cancel();
        if (_stranger?.socket == socket) _endAsking();
        if (_phone != socket) return;
        _phone = null;
        connected.value = false;
      },
    );
  }

  /// Lets in a phone that signed with a key kept here, and asks any other for
  /// its key.
  Future<void> _recognise(
    WebSocket socket,
    String nonce,
    ({String proof, String nonce, String name}) hi,
    void Function() recognised,
  ) async {
    var keys = const <String>{};
    try {
      keys = await known();
    } catch (error) {
      debugPrint('Reading the allowed phones failed: $error');
    }
    if (socket.readyState != WebSocket.open) return;
    for (final key in keys) {
      if (sameProof(helloProof(key, nonce), hi.proof)) {
        recognised();
        return _letIn(socket, welcomeProof(key, hi.nonce));
      }
    }
    _say(socket, 'new');
  }

  void _ask(
    WebSocket socket,
    String key,
    ({String proof, String nonce, String name}) hi,
  ) {
    final name = hi.name;
    final other = _stranger;
    if (other != null) {
      // One question at a time. The same phone, back again, takes its own
      // place; another one has to come back later.
      if (other.key != key) {
        unawaited(socket.close());
        return;
      }
      _endAsking();
      unawaited(other.socket.close());
    }
    final clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    _stranger = (
      socket: socket,
      key: key,
      nonce: hi.nonce,
      timer: Timer(askFor, () => _answer(socket, false)),
    );
    asking.value = TvAsk(
      clean.isEmpty ? 'this phone' : clean.substring(0, min(clean.length, 40)),
      (allowed) => _answer(socket, allowed),
    );
    _say(socket, 'asking');
  }

  void _answer(WebSocket socket, bool allowed) {
    final stranger = _stranger;
    if (stranger == null || stranger.socket != socket) return;
    _endAsking();
    if (!allowed) {
      _say(socket, 'no');
      unawaited(socket.close());
      return;
    }
    unawaited(
      keep(stranger.key).catchError((Object error) {
        debugPrint('Keeping the phone failed: $error');
      }),
    );
    _letIn(socket, welcomeProof(stranger.key, stranger.nonce));
  }

  void _letIn(WebSocket socket, String proof) {
    // The newest phone has the screen.
    unawaited(_phone?.close());
    _phone = socket;
    connected.value = true;
    socket.add(jsonEncode({'is': 'welcome', 'proof': proof}));
  }

  void _endAsking() {
    _stranger?.timer.cancel();
    _stranger = null;
    asking.value = null;
  }

  void _say(WebSocket socket, String word) {
    if (socket.readyState != WebSocket.open) return;
    socket.add(jsonEncode({'is': word}));
  }

  Future<void> close() async {
    final stranger = _stranger;
    _endAsking();
    await stranger?.socket.close();
    await _phone?.close();
    await _server?.close(force: true);
  }
}

class TvApp extends StatelessWidget {
  const TvApp({
    super.key,
    required this.messages,
    required this.connected,
    required this.keepAwake,
    this.asking,
  });

  final Stream<TvMessage> messages;
  final ValueNotifier<bool> connected;
  final Future<void> Function(bool) keepAwake;

  /// A phone asking to be let in, while there is one.
  final ValueListenable<TvAsk?>? asking;

  @override
  Widget build(BuildContext context) {
    final screen = TvScreen(
      messages: messages,
      connected: connected,
      keepAwake: keepAwake,
    );
    return MaterialApp(
      title: 'Col du Sofa',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      home: switch (asking) {
        null => screen,
        final asking => Stack(
          fit: StackFit.expand,
          children: [
            screen,
            ValueListenableBuilder(
              valueListenable: asking,
              builder: (_, ask, _) =>
                  ask == null ? const SizedBox.shrink() : TvQuestion(ask),
            ),
          ],
        ),
      },
    );
  }
}

class TvScreen extends StatefulWidget {
  const TvScreen({
    super.key,
    required this.messages,
    required this.connected,
    required this.keepAwake,
  });

  final Stream<TvMessage> messages;
  final ValueNotifier<bool> connected;
  final Future<void> Function(bool) keepAwake;

  @override
  State<TvScreen> createState() => _TvScreenState();
}

class _TvScreenState extends State<TvScreen>
    with SingleTickerProviderStateMixin {
  late final StreamSubscription<TvMessage> _listening;
  late final Ticker _ticker;
  Timer? _nextPicture;

  TvRideStart? _ride;
  RouteTrack? _track;
  final _art = RideArt();
  TvHomeNow _home = const TvHomeNow();
  final _motion = RideMotion();
  final _slope = ValueNotifier<double>(0);
  final _speed = ValueNotifier<double?>(0);
  final _watts = ValueNotifier<int?>(null);

  /// Whether anything may move in the picture being asked for now.
  final _pace = ValueNotifier<bool>(true);

  /// The figures of a ride just saved, shown for a while.
  List<(String, String)> _summary = const [];
  Timer? _summaryTimer;

  /// The last word from the phone, and the figures on screen, which follow it
  /// only once a second so they can be read.
  TvRideNow? _latest;
  TvRideNow? _figures;
  Duration _figuresAt = Duration.zero;
  Duration _tickedAt = Duration.zero;
  double _sinceHeard = 0;
  double _pedals = 0;
  double _clock = 0;

  /// The draft zone as last drawn, which changes over gently.
  int? _zoneOf;
  Color _zoneColor = const Color(0x00000000);
  double _zoneStrength = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _listening = widget.messages.listen(_hear);
    widget.connected.addListener(_onConnection);
  }

  @override
  void dispose() {
    widget.connected.removeListener(_onConnection);
    _listening.cancel();
    _nextPicture?.cancel();
    _summaryTimer?.cancel();
    _ticker.dispose();
    _motion.dispose();
    _slope.dispose();
    _speed.dispose();
    _watts.dispose();
    _pace.dispose();
    _art.dispose();
    super.dispose();
  }

  void _onConnection() => setState(() {
    if (widget.connected.value) return;
    _speed.value = 0;
    // What the phone last said about the trainer is no longer known.
    _home = TvHomeNow(rider: _home.rider, jersey: _home.jersey);
  });

  void _hear(TvMessage message) {
    switch (message) {
      case TvHomeNow():
        setState(() => _home = message);
      case TvRideStart():
        _summaryTimer?.cancel();
        setState(() {
          _summary = const [];
          _ride = message;
          _track = message.track;
          _latest = null;
          _figures = null;
          _motion.zone = null;
          _motion.box = null;
          _zoneOf = null;
        });
        widget.keepAwake(true);
      case TvRideNow():
        if (_ride == null) return;
        final first = _latest == null;
        final pauseChanged = _latest?.paused != message.paused;
        _latest = message;
        _sinceHeard = 0;
        _followOthers(message);
        _slope.value = message.slope;
        _watts.value = message.watts;
        _speed.value = widget.connected.value && !message.paused
            ? message.speed
            : 0;
        if (first) {
          _motion.distance = message.distance;
          if (!_ticker.isActive) {
            _tickedAt = Duration.zero;
            _figuresAt = Duration.zero;
            _ticker.start();
          }
        }
        if (first || pauseChanged || _atOnce(message)) {
          setState(() => _figures = message);
        }
      case TvRideEnd():
        _summaryTimer?.cancel();
        if (message.summary.isNotEmpty) {
          _summaryTimer = Timer(
            const Duration(seconds: 90),
            () => setState(() => _summary = const []),
          );
        }
        _nextPicture?.cancel();
        _ticker
          ..stop()
          ..muted = false;
        _pace.value = true;
        _watts.value = null;
        setState(() {
          _summary = message.summary;
          _ride = null;
          _track = null;
          _latest = null;
          _figures = null;
          _motion.others.clear();
          _motion.zone = null;
          _motion.box = null;
        });
        widget.keepAwake(false);
    }
  }

  /// Some changes cannot wait for the figures' turn: a countdown, a card, or
  /// something the rider has just tapped.
  bool _atOnce(TvRideNow now) {
    final shown = _figures;
    if (shown == null) return true;
    if (shown.near != now.near || shown.others.length != now.others.length) {
      return true;
    }
    return jsonEncode(shown.race?.toJson()) != jsonEncode(now.race?.toJson());
  }

  void _followZone(TvZone? zone, double dt) {
    if (zone == null || zone.of < 0 || zone.of >= _motion.others.length) {
      _motion.zone = null;
      _zoneOf = null;
      return;
    }
    if (zone.of != _zoneOf) {
      _zoneOf = zone.of;
      _zoneColor = Color(zone.color);
      _zoneStrength = 0;
    }
    final step = min(1.0, dt * 4);
    _zoneColor = Color.lerp(_zoneColor, Color(zone.color), step)!;
    _zoneStrength += (zone.strength - _zoneStrength) * step;
    _motion.zone = (
      of: _motion.others[zone.of],
      length: Race.zone,
      color: _zoneColor,
      strength: _zoneStrength,
    );
  }

  void _followOthers(TvRideNow now) {
    final others = _motion.others;
    final same =
        others.length == now.others.length &&
        [
          for (var i = 0; i < others.length; i++)
            others[i].tag == now.others[i].tag,
        ].every((ok) => ok);
    if (!same) {
      others
        ..clear()
        ..addAll([
          for (final o in now.others)
            OtherRider(
              o.look,
              Color(o.jersey),
              o.lane,
              o.tag,
              faded: o.faded,
              distance: o.distance,
            ),
        ]);
    }
  }

  void _tick(Duration elapsed) {
    final latest = _latest, track = _track;
    if (latest == null) return;
    final due = elapsed - _figuresAt >= const Duration(seconds: 1);
    if (due) {
      _figuresAt = elapsed;
      setState(() => _figures = latest);
    }
    // An even thirty pictures a second looks calmer on a TV than as many as it
    // can manage: no picture is asked for until just before every second
    // refresh of the screen. The road of a free ride is let off only after
    // this picture: stopped here, it would never have had its turn.
    _ticker.muted = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ticker.muted) _pace.value = false;
    });
    _nextPicture = Timer(const Duration(milliseconds: 24), () {
      _ticker.muted = false;
      _pace.value = true;
    });
    // Without a route the road moves by itself, at the same pace.
    if (track == null) return;
    final dt = min((elapsed - _tickedAt).inMicroseconds / 1e6, 0.2);
    _tickedAt = elapsed;
    final going = widget.connected.value && !latest.paused;
    final moving = going && latest.speed > 0;
    _sinceHeard += dt;
    // Between two words from the phone everybody runs on at their last speed,
    // and eases over to what the next word says. In a race the others ride on
    // while this rider stands.
    final ease = min(1.0, dt * 3);
    double follow(double shown, double said, double kmh) {
      final speed = going ? kmh / 3.6 : 0.0;
      final target = said + speed * min(_sinceHeard, 1.0);
      if ((target - shown).abs() > 60) return target;
      final next = shown + speed * dt;
      return min(track.length, next + (target - next) * ease);
    }

    for (var i = 0; i < _motion.others.length; i++) {
      final other = _motion.others[i];
      final said = latest.others[i];
      other.distance = follow(
        other.distance,
        said.distance,
        said.speed ?? latest.speed,
      );
    }
    _motion.box = latest.box;
    _followZone(latest.zone, dt);
    if (moving) {
      _pedals += (latest.cadence ?? 0) / 60 * dt;
      _clock += dt;
    }
    _motion.move(
      distance: follow(_motion.distance, latest.distance, latest.speed),
      pedals: _pedals,
      clock: _clock,
      speed: moving ? latest.speed : 0,
      pose: Pose.values.asNameMap()[latest.pose] ?? Pose.rolling,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ride = _ride, track = _track, figures = _figures;
    return Scaffold(
      backgroundColor: const Color(0xff11132a),
      body: _summary.isNotEmpty
          ? _Summary(_summary)
          : figures?.race?.result != null
          ? TvRaceResult(figures!.race!.result!)
          : ride == null || figures == null
          ? TvHome(home: _home, phone: widget.connected.value, art: _art)
          : TvRideView(
              ride: ride,
              track: track,
              now: figures,
              watts: _watts,
              motion: _motion,
              art: _art,
              slope: _slope,
              speed: _speed,
              pace: _pace,
              connected: widget.connected.value,
            ),
    );
  }
}

/// What a ride came to, big enough to read while getting your breath back.
class _Summary extends StatelessWidget {
  const _Summary(this.rows);

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Well ridden',
              style: TextStyle(fontSize: 72, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: 1100,
              child: Wrap(
                alignment: WrapAlignment.center,
                runSpacing: 36,
                children: [
                  for (final (label, value) in rows)
                    SizedBox(
                      width: 366,
                      child: Column(
                        children: [
                          Text(
                            value,
                            style: const TextStyle(
                              fontSize: 58,
                              fontWeight: FontWeight.w800,
                              color: Color(0xff4fe08f),
                            ),
                          ),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 26,
                              color: Color(0xffdcd9f2),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
