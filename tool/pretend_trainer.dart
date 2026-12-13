/// A trainer that exists only in the browser preview.
library;

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:mein_trainer/ble/ble_transport.dart';
import 'package:mein_trainer/fec/fec.dart';
import 'package:mein_trainer/heart_rate/heart_rate.dart';

/// What the pretend rider does, whatever the road and the workout ask.
typedef Effort = ({int watts, int rpm, double kmh});

/// Pedals steadily; a steeper slope means more power, slower legs and less
/// speed. It can also act out one [Effort], or switch off and wake again as a
/// trainer without its power supply does.
class PretendTrainer implements BleTransport {
  Effort? _effort;
  int _failures = 0;
  bool _sleepy = false;
  bool _off = false;
  Timer? _nap;
  StreamController<bool> _link = StreamController<bool>.broadcast();

  /// Sets what happens on the next ride.
  void act({Effort? effort, bool sleepy = false, int failures = 0}) {
    _effort = effort;
    _failures = failures;
    _sleepy = sleepy;
    _off = false;
    _nap?.cancel();
  }

  final _values = StreamController<Uint8List>.broadcast();
  final _random = Random();
  Timer? _timer;
  double _grade = 0;
  double _wind = 0;
  double? _target;
  double _power = 160;
  double _speed = 28;

  @override
  Future<void> prepare() async {}

  @override
  Stream<FoundDevice> scanForTrainers() async* {
    await Future<void>.delayed(const Duration(seconds: 1));
    yield const FoundDevice('preview', 'Tacx Neo 2T (pretend)');
  }

  /// A strap whose heart beats faster the harder the riding gets.
  final _beats = StreamController<Uint8List>.broadcast();
  Timer? _heart;
  double _bpm = 95;

  @override
  Stream<FoundDevice> scanForHeartRate() async* {
    await Future<void>.delayed(const Duration(seconds: 1));
    yield const FoundDevice('strap', 'Polar H10 (pretend)');
  }

  @override
  Future<Set<String>> connect(String deviceId) async {
    if (deviceId == 'strap') {
      _heart = Timer.periodic(const Duration(seconds: 1), (_) {
        _bpm += (70 + _power * 0.4 - _bpm) * 0.1;
        _beats.add(Uint8List.fromList([0x06, _bpm.round()]));
      });
      return {heartRateService};
    }
    if (_off) throw const BleProblem('The trainer is asleep.');
    if (_failures > 0) {
      _failures--;
      throw StateError('Unknown Error 147, connection timed out');
    }
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _link = StreamController<bool>.broadcast();
    // Ten seconds of riding, then as long switched off, over and over.
    if (_sleepy) _nap = Timer(const Duration(seconds: 10), _sleep);
    return {fecService};
  }

  void _sleep() {
    _off = true;
    _timer?.cancel();
    _link.add(false);
    _nap = Timer(const Duration(seconds: 8), () => _off = false);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    if (deviceId == 'strap') {
      _heart?.cancel();
      return;
    }
    _timer?.cancel();
    // While it sleeps, the timer that wakes it must run on.
    if (!_off) _nap?.cancel();
  }

  @override
  Stream<bool> connectionChanges(String deviceId) =>
      deviceId == 'strap' ? const Stream.empty() : _link.stream;

  @override
  Future<Stream<Uint8List>> subscribe(
    String deviceId,
    String service,
    String characteristic, {
    bool indications = false,
  }) async => service == heartRateService ? _beats.stream : _values.stream;

  @override
  Future<void> write(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
  ) async {
    if (value[4] == windResistancePage) {
      _wind = value[10] - 127;
    } else if (value[4] == trackResistancePage) {
      _grade = (value[9] | value[10] << 8) / 100 - 200;
      _target = null;
    } else if (value[4] == targetPowerPage) {
      _target = (value[10] | value[11] << 8) / 4;
    }
  }

  void _tick() {
    final effort = _effort;
    // Legs slow down as the road gets steeper.
    final int watts, rpm;
    if (effort != null) {
      _power = effort.watts.toDouble();
      _speed = effort.kmh;
      watts = effort.watts == 0 ? 0 : effort.watts + _random.nextInt(11) - 5;
      rpm = effort.rpm == 0 ? 0 : effort.rpm + _random.nextInt(3);
    } else {
      _power += ((_target ?? max(80, 160 + _grade * 7)) - _power) * 0.3;
      _speed += (max(6, 28 - _grade * 2.1 - _wind * 0.25) - _speed) * 0.2;
      watts = (_power + _random.nextInt(11) - 5).round();
      rpm = max(55, 88 - _grade * 2).round() + _random.nextInt(3);
    }
    final millimetresPerSecond = (_speed / 0.0036).round();
    _send([
      generalPage, 25, 0, 0, //
      millimetresPerSecond & 0xff, millimetresPerSecond >> 8, 0xff, 0x30,
    ]);
    _send([trainerPage, 0, rpm, 0, 0, watts & 0xff, watts >> 8, 0x30]);
  }

  void _send(List<int> page) {
    // The same frame as a command, marked as coming from the trainer.
    final message = fecMessage(page);
    message[2] = 0x4e;
    message[12] ^= 0x4f ^ 0x4e;
    _values.add(message);
  }
}
