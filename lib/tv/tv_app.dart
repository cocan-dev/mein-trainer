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
import '../sound/sound_director.dart';
import '../sound/sound_out.dart';
import '../sound/sound_settings.dart';
import '../ui/ride_art.dart';
import '../ui/rider_art.dart';
import '../ui/route_view.dart';
import 'tv_home.dart';
import 'tv_message.dart';
import 'tv_code.dart';
import 'tv_ride_view.dart';
import 'tv_secret.dart';

/// A phone the TV does not know yet, and the code its owner must type on it.
class TvPairing {
  TvPairing({required this.name, required this.code, required this.cancel});

  final String name;

  /// As shown, in groups of four.
  final String code;
  final VoidCallback cancel;
}

class _Meeting {
  _Meeting(this.socket, this.nonce);

  final WebSocket socket;

  /// What the TV made up for this meeting.
  final String nonce;
  bool said = false;

  /// Another phone took the screen. What this one says is no longer heard.
  bool replaced = false;
  LockedLine? line;
}

class _Stranger {
  _Stranger(this.meeting, this.name, this.phoneNonce, this.code, this.key)
    : left = 0;

  final _Meeting meeting;
  final String name;
  final String phoneNonce;
  String code;
  String key;
  int left;
  late Timer timer;
}

/// Takes the phone's messages off the network. A phone is heard only once it
/// has shown that it has the key the TV keeps for it, or the code the TV shows
/// for a phone it does not know. What it says after that is locked.
class TvReceiver {
  TvReceiver({
    required this.id,
    required this.known,
    required this.keep,
    this.forget,
    this.closeApp,
    this.port = tvRidePort,
    this.askFor = const Duration(minutes: 2),
    this.rounds = pairingRounds,
    this.tries = 3,
  });

  /// What this TV calls itself, so a phone knows which key is meant.
  final String id;

  /// The keys of the phones let in before, and how to add one or take one
  /// away.
  final Future<Set<String>> Function() known;
  final Future<void> Function(String key) keep;
  final Future<void> Function(String key)? forget;

  /// Puts the app away, when the phone says the riding is over.
  final Future<void> Function()? closeApp;

  /// How long a code stays good, and how many wrong ones are let through.
  final Duration askFor;
  final int rounds;
  final int tries;
  final int port;
  final _messages = StreamController<TvMessage>.broadcast();
  final connected = ValueNotifier(false);

  /// The code on screen, if there is one.
  final pairing = ValueNotifier<TvPairing?>(null);
  HttpServer? _server;
  WebSocket? _phone;
  _Meeting? _current;
  String? _phoneKey;
  _Stranger? _stranger;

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
    final meeting = _Meeting(socket, randomHex());
    socket.add(
      jsonEncode({'is': 'who', 'tv': id, 'nonce': meeting.nonce, 'v': 2}),
    );
    final patience = Timer(const Duration(seconds: 10), socket.close);
    // One word at a time, in the order they came.
    var heard = Future<void>.value();
    socket.listen(
      (data) {
        heard = heard.then((_) => _hear(meeting, data, patience)).catchError((
          Object error,
        ) {
          debugPrint('Hearing the phone failed: $error');
        });
      },
      onError: (Object _) {},
      onDone: () {
        patience.cancel();
        if (_stranger?.meeting == meeting) _endPairing();
        if (_phone != socket) return;
        _phone = null;
        _phoneKey = null;
        connected.value = false;
      },
    );
  }

  Future<void> _hear(_Meeting meeting, Object? data, Timer patience) async {
    final line = meeting.line;
    if (line != null) {
      // Let in: only locked messages count from here on.
      if (data is! List<int> || meeting.replaced) return;
      final json = await line.unlock(data);
      if (meeting.replaced) return;
      if (json case {'is': 'bye'}) {
        unawaited(closeApp?.call());
      } else if (json case {'is': 'forget'}) {
        final key = _phoneKey;
        if (key != null) unawaited(forget?.call(key));
        unawaited(meeting.socket.close());
      } else if (TvMessage.fromJson(json) case final message?) {
        _messages.add(message);
      }
      return;
    }
    if (data is! String) return;
    Object? json;
    try {
      json = jsonDecode(data);
    } on FormatException {
      return;
    }
    switch (json) {
      case {
            'is': 'hi',
            'proof': final String proof,
            'nonce': final String theirs,
            'name': final String name,
          }
          when !meeting.said:
        meeting.said = true;
        patience.cancel();
        await _recognise(meeting, proof, theirs, name);
      case {
            'is': 'new',
            'nonce': final String theirs,
            'name': final String name,
          }
          when !meeting.said:
        meeting.said = true;
        patience.cancel();
        await _startPairing(meeting, theirs, name);
      case {'is': 'try', 'proof': final String proof}
          when _stranger?.meeting == meeting:
        await _try(_stranger!, proof);
    }
  }

  /// Lets in a phone that signed with a key kept here, and shows a code to
  /// any other.
  Future<void> _recognise(
    _Meeting meeting,
    String proof,
    String theirs,
    String name,
  ) async {
    var keys = const <String>{};
    try {
      keys = await known();
    } catch (error) {
      debugPrint('Reading the allowed phones failed: $error');
    }
    if (meeting.socket.readyState != WebSocket.open) return;
    for (final key in keys) {
      if (sameProof(helloProof(key, meeting.nonce), proof)) {
        return _letIn(meeting, key, theirs);
      }
    }
    await _startPairing(meeting, theirs, name);
  }

  Future<void> _startPairing(
    _Meeting meeting,
    String phoneNonce,
    String name,
  ) async {
    // One code at a time. The newest phone takes the place: it is the one
    // the person is holding.
    final other = _stranger;
    if (other != null) {
      _endPairing();
      unawaited(other.meeting.socket.close());
    }
    final code = newCode();
    final key = await pairingKey(
      code,
      id,
      meeting.nonce,
      phoneNonce,
      rounds: rounds,
    );
    if (meeting.socket.readyState != WebSocket.open) return;
    final stranger = _Stranger(meeting, name, phoneNonce, code, key)
      ..left = tries;
    stranger.timer = Timer(askFor, () {
      if (_stranger != stranger) return;
      _endPairing();
      _say(meeting.socket, 'no');
      unawaited(meeting.socket.close());
    });
    _stranger = stranger;
    _show(stranger);
    _say(meeting.socket, 'pair');
  }

  void _show(_Stranger stranger) {
    final clean = stranger.name.replaceAll(RegExp(r'\s+'), ' ').trim();
    pairing.value = TvPairing(
      name: clean.isEmpty
          ? 'This phone'
          : clean.substring(0, min(clean.length, 40)),
      code: showCode(stranger.code),
      cancel: () {
        if (_stranger != stranger) return;
        _endPairing();
        _say(stranger.meeting.socket, 'no');
        unawaited(stranger.meeting.socket.close());
      },
    );
  }

  Future<void> _try(_Stranger stranger, String proof) async {
    final meeting = stranger.meeting;
    final right = pairProof(stranger.key, meeting.nonce, stranger.phoneNonce);
    if (sameProof(proof, right)) {
      _endPairing();
      try {
        await keep(stranger.key);
      } catch (error) {
        debugPrint('Keeping the phone failed: $error');
        _say(meeting.socket, 'no');
        unawaited(meeting.socket.close());
        return;
      }
      return _letIn(meeting, stranger.key, stranger.phoneNonce);
    }
    stranger.left--;
    if (stranger.left <= 0) {
      // Out of tries: the code is thrown away and a new one is shown.
      stranger.code = newCode();
      stranger.key = await pairingKey(
        stranger.code,
        id,
        meeting.nonce,
        stranger.phoneNonce,
        rounds: rounds,
      );
      stranger.left = tries;
      if (_stranger != stranger) return;
      _show(stranger);
      _say(meeting.socket, 'wrong', {'left': 0});
    } else {
      _say(meeting.socket, 'wrong', {'left': stranger.left});
    }
  }

  void _letIn(_Meeting meeting, String key, String phoneNonce) {
    final socket = meeting.socket;
    if (socket.readyState != WebSocket.open) return;
    // The newest phone has the screen.
    unawaited(_phone?.close());
    _current?.replaced = true;
    _current = meeting;
    meeting.line = LockedLine(key, meeting.nonce, phoneNonce);
    _phone = socket;
    _phoneKey = key;
    connected.value = true;
    socket.add(
      jsonEncode({'is': 'welcome', 'proof': welcomeProof(key, phoneNonce)}),
    );
  }

  void _endPairing() {
    _stranger?.timer.cancel();
    _stranger = null;
    pairing.value = null;
  }

  void _say(WebSocket socket, String word, [Map<String, Object?>? more]) {
    if (socket.readyState != WebSocket.open) return;
    socket.add(jsonEncode({'is': word, ...?more}));
  }

  /// Cuts the line to the phone, as a bad network would.
  @visibleForTesting
  Future<void> dropPhone() async => _phone?.close();

  Future<void> close() async {
    final stranger = _stranger;
    _endPairing();
    await stranger?.meeting.socket.close();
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
    this.pairing,
    this.sound = const NoSound(),
  });

  final Stream<TvMessage> messages;
  final ValueNotifier<bool> connected;
  final Future<void> Function(bool) keepAwake;

  /// Where the sound of a ride comes out.
  final SoundOut sound;

  /// The code to type on a phone that wants in, while there is one.
  final ValueListenable<TvPairing?>? pairing;

  @override
  Widget build(BuildContext context) {
    final screen = TvScreen(
      messages: messages,
      connected: connected,
      keepAwake: keepAwake,
      sound: sound,
    );
    return MaterialApp(
      title: 'Col du Sofa',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      home: switch (pairing) {
        null => screen,
        final pairing => Stack(
          fit: StackFit.expand,
          children: [
            screen,
            ValueListenableBuilder(
              valueListenable: pairing,
              builder: (_, code, _) =>
                  code == null ? const SizedBox.shrink() : TvCode(code),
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
    this.sound = const NoSound(),
  });

  final Stream<TvMessage> messages;
  final ValueNotifier<bool> connected;
  final Future<void> Function(bool) keepAwake;
  final SoundOut sound;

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

  /// What is heard, as the phone has set it for this ride, and when the
  /// phone last spoke, to know how long the sound has gone on.
  late final _sound = SoundDirector(widget.sound, settings: () => _heard);
  SoundSettings _heard = const SoundSettings();
  final _since = Stopwatch()..start();
  Duration _lastSound = Duration.zero;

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
    _sound.hush();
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
    // The phone makes the sound now.
    _sound.hush();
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
        _heard = switch (message.sound) {
          final text? => SoundSettings.fromText(text),
          null => const SoundSettings(),
        };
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
        _listen(message);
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
        _sound.hush();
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

  /// Makes the sound of the ride as it stands, unless the phone is to make it.
  void _listen(TvRideNow now) {
    final at = _since.elapsed;
    final dt = ((at - _lastSound).inMicroseconds / 1e6).clamp(0.05, 1.0);
    _lastSound = at;
    if (_heard.tvQuiet || !widget.connected.value) {
      _sound.hush();
      return;
    }
    final track = _track;
    final weather = now.weather;
    _sound.update(
      SoundScene(
        kmh: now.paused ? 0 : now.speed,
        grade: now.slope,
        tucked: now.pose == Pose.tucked.name,
        sky: weather?.sky,
        strength: weather?.strength ?? 1,
        night: weather?.night ?? false,
        progress: track == null || track.length <= 0
            ? 0
            : (now.distance / track.length).clamp(0.0, 1.0),
        riding: !now.paused,
        gaps: {
          for (final other in now.others)
            if (!other.faded) other.tag: other.distance - now.distance,
        },
        words: now.cheer?.text,
      ),
      dt,
    );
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
    // The figures change when the second on the clock does, so that it ticks
    // second by second. Standing still, they still follow once in a while.
    final shown = _figures;
    final ticked =
        shown != null &&
        latest.seconds.floor() != shown.seconds.floor() &&
        elapsed - _figuresAt >= const Duration(milliseconds: 600);
    final due =
        ticked ||
        elapsed - _figuresAt >=
            (shown == null
                ? const Duration(seconds: 1)
                : const Duration(milliseconds: 1250));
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
