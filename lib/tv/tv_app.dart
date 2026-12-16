/// The app on the TV. It waits for a phone to tell it about a ride, and draws
/// that ride. It has nothing to press.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../routes/route_track.dart';
import '../ui/ride_art.dart';
import '../ui/rider_art.dart';
import '../ui/route_view.dart';
import 'tv_message.dart';
import 'tv_ride_view.dart';

/// Takes the phone's messages off the network.
class TvReceiver {
  TvReceiver({this.port = tvRidePort});

  final int port;
  final _messages = StreamController<TvMessage>.broadcast();
  final connected = ValueNotifier(false);
  HttpServer? _server;
  WebSocket? _phone;

  Stream<TvMessage> get messages => _messages.stream;

  Future<void> start() async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server = server;
    server.listen((request) async {
      if (!WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.statusCode = HttpStatus.badRequest;
        unawaited(request.response.close());
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      // The newest phone has the screen.
      unawaited(_phone?.close());
      _phone = socket;
      socket.pingInterval = const Duration(seconds: 3);
      connected.value = true;
      socket.listen(
        (text) {
          if (text is! String || _phone != socket) return;
          Object? json;
          try {
            json = jsonDecode(text);
          } on FormatException {
            return;
          }
          if (TvMessage.fromJson(json) case final message?) {
            _messages.add(message);
          }
        },
        onError: (Object _) {},
        onDone: () {
          if (_phone != socket) return;
          _phone = null;
          connected.value = false;
        },
      );
    });
  }

  Future<void> close() async {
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
  });

  final Stream<TvMessage> messages;
  final ValueNotifier<bool> connected;
  final Future<void> Function(bool) keepAwake;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mein Trainer',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    home: TvScreen(
      messages: messages,
      connected: connected,
      keepAwake: keepAwake,
    ),
  );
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
  RideArt? _art;
  final _motion = RideMotion();
  final _slope = ValueNotifier<double>(0);
  final _speed = ValueNotifier<double?>(0);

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
    _pace.dispose();
    _art?.dispose();
    super.dispose();
  }

  void _onConnection() => setState(() {
    if (!widget.connected.value) _speed.value = 0;
  });

  void _hear(TvMessage message) {
    switch (message) {
      case TvRideStart():
        _summaryTimer?.cancel();
        setState(() {
          _summary = const [];
          _ride = message;
          _track = message.track;
          _art ??= RideArt();
          _latest = null;
          _figures = null;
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
        if (first || pauseChanged) setState(() => _figures = message);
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
        setState(() {
          _summary = message.summary;
          _ride = null;
          _track = null;
          _latest = null;
          _figures = null;
          _motion.others.clear();
        });
        widget.keepAwake(false);
    }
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
    // refresh of the screen.
    _ticker.muted = true;
    _pace.value = false;
    _nextPicture = Timer(const Duration(milliseconds: 24), () {
      _ticker.muted = false;
      _pace.value = true;
    });
    // Without a route the road moves by itself, at the same pace.
    if (track == null) return;
    final dt = min((elapsed - _tickedAt).inMicroseconds / 1e6, 0.2);
    _tickedAt = elapsed;
    final moving = widget.connected.value && !latest.paused && latest.speed > 0;
    _sinceHeard += dt;
    // Between two words from the phone the ride runs on at its last speed,
    // and eases over to what the next word says.
    final ahead = moving ? latest.speed / 3.6 * min(_sinceHeard, 1.0) : 0.0;
    final ease = min(1.0, dt * 3);
    double follow(double shown, double said) {
      final target = said + ahead;
      if ((target - shown).abs() > 60) return target;
      final next = shown + (moving ? latest.speed / 3.6 * dt : 0);
      return min(track.length, next + (target - next) * ease);
    }

    for (var i = 0; i < _motion.others.length; i++) {
      final other = _motion.others[i];
      other.distance = follow(other.distance, latest.others[i].distance);
    }
    if (moving) {
      _pedals += (latest.cadence ?? 0) / 60 * dt;
      _clock += dt;
    }
    _motion.move(
      distance: follow(_motion.distance, latest.distance),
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
          : ride == null || figures == null
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Mein Trainer',
                    style: TextStyle(fontSize: 72, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Start a ride on your phone',
                    style: TextStyle(fontSize: 34, color: Color(0xffdcd9f2)),
                  ),
                ],
              ),
            )
          : TvRideView(
              ride: ride,
              track: track,
              now: figures,
              motion: _motion,
              art: _art!,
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
