import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ble/ble_transport.dart';
import '../fec/fec.dart';
import '../fec/fec_protocol.dart';
import '../ftms/ftms.dart';
import '../ftms/ftms_protocol.dart';
import 'trainer_protocol.dart';

enum LinkState { disconnected, connecting, connected }

/// Talks to one trainer and keeps the numbers of the current ride.
///
/// Every value has its own notifier, so the screen only redraws what changed.
class TrainerController {
  TrainerController(
    this._ble, {
    this.now = DateTime.now,
    this.responseTimeout = const Duration(seconds: 3),
    this.staleAfter = const Duration(seconds: 3),
    this.retryPause = const Duration(seconds: 1),
    this.clockEvery = const Duration(milliseconds: 250),
  });

  /// How often connecting is tried before the rider is told it failed, and the
  /// rest before the next try.
  static const tries = 2;
  final Duration retryPause;

  /// How often the time is moved on between two reports from the trainer, which
  /// come about every second and a quarter. Without this the clock on screen
  /// stands still for a moment and then skips.
  final Duration clockEvery;
  Timer? _clockTimer;

  /// Counts the attempts to connect, so that an old one can be told apart.
  int _session = 0;

  /// The technical side of [problem], for whoever wants to see it.
  String? problemDetails;

  static const minSlope = -10.0;
  static const maxSlope = 20.0;
  static const slopeStep = 0.5;
  static const windStep = 2.0;
  static const maxWind = 60.0;

  /// Longer gaps between two packets are dropouts and are not counted.
  static const _maxGap = Duration(seconds: 2);

  final BleTransport _ble;
  final DateTime Function() now;
  final Duration responseTimeout;
  final Duration staleAfter;

  final link = ValueNotifier(LinkState.disconnected);

  /// Whether a lost trainer is being looked for. An unpowered one switches off
  /// when the pedaling stops, so the search goes on until it answers again or
  /// the ride ends.
  final reconnecting = ValueNotifier(false);

  /// The rest between two tries.
  static const retryAfter = Duration(seconds: 2);
  Timer? _retryTimer;
  final power = ValueNotifier<int?>(null);
  final cadence = ValueNotifier<int?>(null);
  final speed = ValueNotifier<double?>(null);
  final distanceMeters = ValueNotifier<double>(0);
  final movingTime = ValueNotifier(Duration.zero);
  final slope = ValueNotifier<double>(0);

  /// The wind met head on while riding a slope, in km/h.
  final headwind = ValueNotifier<double>(0);

  /// The power the trainer is holding, or null while riding a slope.
  final targetPower = ValueNotifier<int?>(null);

  /// While true, distance and time stand still. The trainer keeps working.
  final paused = ValueNotifier(false);

  /// Something the rider should know, or null.
  final problem = ValueNotifier<String?>(null);

  String? _deviceId;
  TrainerProtocol? _protocol;
  StreamSubscription<bool>? _connection;
  Future<void> _queue = Future.value();
  double? _sentSlope;
  double _sentWind = 0;
  int? _sentTarget;
  bool _resistanceQueued = false;
  double? _riderKg;
  double? _sentRiderKg;
  DateTime? _lastSpeedAt;
  Timer? _staleTimer;
  Duration _movingTime = Duration.zero;

  Future<void> connect(String deviceId) async {
    if (link.value != LinkState.disconnected) return;
    if (deviceId != _deviceId) _resetRide();
    _deviceId = deviceId;
    link.value = LinkState.connecting;
    problem.value = null;
    problemDetails = null;
    final session = ++_session;
    // True once the ride has ended, or another attempt has taken over.
    bool overtaken() => session != _session || _deviceId != deviceId;

    for (var attempt = 1; ; attempt++) {
      // Named in the error details, so a failed attempt says how far it got.
      var step = 'opening the Bluetooth link';
      TrainerProtocol? protocol;
      try {
        final services = await _ble.connect(deviceId);
        if (overtaken()) {
          if (_deviceId != deviceId) {
            await _ble.disconnect(deviceId).catchError((_) {});
          }
          return;
        }
        _connection = _ble.connectionChanges(deviceId).listen((connected) {
          if (!connected) _lost();
        });
        protocol = _protocol = _protocolFor(deviceId, services);
        await protocol.open();
        step = 'setting the slope';
        _sentSlope = null;
        _sentTarget = null;
        await _enqueue(_sendResistance);
        step = 'sending your weight';
        _sentRiderKg = null;
        await _enqueue(_sendRiderWeight);
        if (overtaken()) return;
        link.value = LinkState.connected;
        _stopSearching();
        return;
      } catch (error) {
        if (step == 'opening the Bluetooth link' && protocol != null) {
          step = protocol.step;
        }
        debugPrint('Connecting failed while $step: $error');
        // The ride may have ended while this try was under way.
        if (overtaken()) return;
        await _close();
        // Android often gives up on the first try and manages the next one.
        // A problem the app names itself would only come back.
        if (attempt < tries && error is! BleProblem) {
          await Future<void>.delayed(retryPause);
          if (overtaken()) return;
          continue;
        }
        link.value = LinkState.disconnected;
        problemDetails = error is BleProblem
            ? error.details
            : 'Failed while $step:\n$error';
        problem.value = error is BleProblem
            ? error.message
            : 'Could not connect to the trainer. Pedal a few turns and close '
                  'other training apps, then try again.';
        return;
      }
    }
  }

  /// The standard service is preferred; Tacx trainers may only have their own.
  TrainerProtocol _protocolFor(String deviceId, Set<String> services) {
    if (services.contains(ftmsService)) {
      return FtmsProtocol(
        ble: _ble,
        deviceId: deviceId,
        onData: _onBikeData,
        onControlLost: _onControlLost,
        responseTimeout: responseTimeout,
      );
    }
    if (services.contains(fecService)) {
      return FecProtocol(ble: _ble, deviceId: deviceId, onData: _onBikeData);
    }
    throw BleProblem(
      'The app cannot control this device. Choose your trainer instead.',
      details:
          'No trainer control found. Services offered:\n${services.join('\n')}',
    );
  }

  /// Ends the ride: flattens the road, then lets go of the trainer.
  Future<void> disconnect() async {
    _session++;
    _stopSearching();
    if (link.value == LinkState.connected) {
      targetPower.value = null;
      slope.value = 0;
      headwind.value = 0;
      await _enqueue(_sendResistance).catchError((_) {});
    }
    await _close();
    link.value = LinkState.disconnected;
    problem.value = null;
    _deviceId = null;
    _resetRide();
  }

  /// Connects again after a dropout, keeping the ride totals and slope.
  Future<void> reconnect() async {
    final id = _deviceId;
    if (id != null) await connect(id);
  }

  /// Kept for every connection from here on. Null leaves the trainer's own.
  void setRiderWeight(double? kg) {
    _riderKg = kg;
    // While disconnected there is nothing to send to; connecting sends it.
    if (_protocol == null) return;
    _enqueue(_sendRiderWeight).catchError((_) {
      if (link.value != LinkState.connected) return;
      problem.value = 'The trainer did not accept your weight.';
    });
  }

  void setSlope(double percent) {
    final stepped = (percent / slopeStep).round() * slopeStep;
    targetPower.value = null;
    slope.value = stepped.clamp(minSlope, maxSlope).toDouble();
    _queueResistance('The trainer did not accept the slope. Try again.');
  }

  /// Adds wind to the slope; less than nothing pushes from behind.
  void setHeadwind(double kmh) {
    final stepped = ((kmh / windStep).round() * windStep)
        .clamp(-maxWind, maxWind)
        .toDouble();
    if (stepped == headwind.value) return;
    headwind.value = stepped;
    if (targetPower.value != null) return;
    _queueResistance('The trainer did not accept the wind.');
  }

  /// Holds the trainer at this power instead of riding a slope.
  void setTargetPower(int watts) {
    slope.value = 0;
    targetPower.value = watts;
    _queueResistance('The trainer did not accept the target power.');
  }

  void _queueResistance(String refused) {
    if (link.value != LinkState.connected || _resistanceQueued) return;
    // Quick changes collapse into one command carrying the newest value.
    _resistanceQueued = true;
    _enqueue(() {
      _resistanceQueued = false;
      return _sendResistance();
    }).then(
      (_) => problem.value = null,
      onError: (Object _) {
        _resistanceQueued = false;
        if (link.value != LinkState.connected) return;
        problem.value = refused;
      },
    );
  }

  void changeSlope(double delta) => setSlope(slope.value + delta);

  /// Sends one command at a time, as trainers require.
  Future<void> _enqueue(Future<void> Function() work) {
    final done = _queue.then((_) => work());
    _queue = done.catchError((_) {});
    return done;
  }

  /// The slope or the target power, whichever is being ridden.
  Future<void> _sendResistance() async {
    final watts = targetPower.value;
    if (watts != null) {
      if (watts == _sentTarget) return;
      await _protocol!.setTargetPower(watts);
      _sentTarget = watts;
      _sentSlope = null;
    } else {
      final wanted = slope.value;
      final wind = headwind.value;
      if (wanted == _sentSlope && wind == _sentWind) return;
      await _protocol!.setSlope(wanted, headwindKmh: wind);
      _sentSlope = wanted;
      _sentWind = wind;
      _sentTarget = null;
    }
  }

  Future<void> _sendRiderWeight() async {
    final kg = _riderKg;
    final protocol = _protocol;
    if (kg == null || protocol == null || kg == _sentRiderKg) return;
    await protocol.setRiderWeight(kg);
    _sentRiderKg = kg;
  }

  void _onControlLost() {
    _sentSlope = null;
    _sentTarget = null;
    problem.value =
        'Control of the trainer was lost. Change the slope '
        'to take it back.';
  }

  void _onBikeData(BikeData data) {
    if (data.powerW != null) power.value = data.powerW;
    if (data.cadenceRpm != null) cadence.value = data.cadenceRpm!.round();
    if (data.speedKmh != null) _addSpeed(data.speedKmh!);
    _staleTimer?.cancel();
    _staleTimer = Timer(staleAfter, _blankLiveValues);
  }

  void _addSpeed(double kmh) {
    final at = now();
    final previousAt = _lastSpeedAt;
    final previous = speed.value;
    if (!paused.value &&
        previousAt != null &&
        previous != null &&
        previous > 0) {
      final gap = at.difference(previousAt);
      if (gap <= _maxGap) {
        _movingTime += gap;
        distanceMeters.value +=
            previous /
            3.6 *
            gap.inMicroseconds /
            Duration.microsecondsPerSecond;
        // Never back, whatever the clock ran on to in between.
        final counted = Duration(seconds: _movingTime.inSeconds);
        if (counted > movingTime.value) movingTime.value = counted;
      }
    }
    _lastSpeedAt = at;
    speed.value = kmh;
    _clockTimer ??= Timer.periodic(clockEvery, (_) => _runOn());
  }

  /// Moves the shown time on by what has passed since the last report, as long
  /// as the wheel turns. The next report then finds it already there.
  void _runOn() {
    final at = _lastSpeedAt, kmh = speed.value;
    if (paused.value || at == null || kmh == null || kmh <= 0) return;
    var gap = now().difference(at);
    if (gap > _maxGap) gap = _maxGap;
    final shown = Duration(seconds: (_movingTime + gap).inSeconds);
    if (shown > movingTime.value) movingTime.value = shown;
  }

  void _blankLiveValues() {
    _clockTimer?.cancel();
    _clockTimer = null;
    power.value = null;
    cadence.value = null;
    speed.value = null;
    _lastSpeedAt = null;
  }

  /// Starts distance and time again from zero.
  void resetTotals() {
    distanceMeters.value = 0;
    _movingTime = Duration.zero;
    movingTime.value = Duration.zero;
    paused.value = false;
  }

  void _resetRide() {
    resetTotals();
    slope.value = 0;
    headwind.value = 0;
    targetPower.value = null;
  }

  void _lost() {
    if (link.value != LinkState.connected) return;
    _close();
    link.value = LinkState.disconnected;
    problem.value = 'Connection to the trainer was lost.';
    reconnecting.value = true;
    _searchLater();
  }

  void _searchLater() {
    _retryTimer?.cancel();
    _retryTimer = Timer(retryAfter, () async {
      if (!reconnecting.value) return;
      await reconnect();
      if (reconnecting.value) _searchLater();
    });
  }

  void _stopSearching() {
    _retryTimer?.cancel();
    reconnecting.value = false;
  }

  Future<void> _close() async {
    final id = _deviceId;
    _connection?.cancel();
    _connection = null;
    _protocol?.close();
    _protocol = null;
    _staleTimer?.cancel();
    _blankLiveValues();
    if (id != null) await _ble.disconnect(id).catchError((_) {});
  }
}
