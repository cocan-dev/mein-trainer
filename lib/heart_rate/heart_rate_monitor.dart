import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ble/ble_transport.dart';
import '../trainer/trainer_controller.dart' show LinkState;
import 'heart_rate.dart';

/// Keeps hold of one heart rate strap: waits for it to show up, connects, and
/// does so again whenever it drops out. A missing strap never stops a ride.
class HeartRateMonitor {
  HeartRateMonitor(
    this._ble, {
    this.retryAfter = const Duration(seconds: 5),
    this.staleAfter = const Duration(seconds: 5),
  });

  final BleTransport _ble;
  final Duration retryAfter;
  final Duration staleAfter;

  /// [LinkState.connecting] covers waiting for the strap to show up.
  final link = ValueNotifier(LinkState.disconnected);
  final bpm = ValueNotifier<int?>(null);

  /// The strap asked for, whether or not it is in reach.
  final strap = ValueNotifier<FoundDevice?>(null);

  StreamSubscription<FoundDevice>? _scan;
  StreamSubscription<bool>? _connection;
  StreamSubscription<Uint8List>? _values;
  Timer? _retry;
  Timer? _stale;
  String? _connectedTo;

  /// Raised to make the results of an earlier attempt count for nothing.
  int _attempt = 0;

  /// Looks for this strap from now on. Asking again for the same one is fine.
  Future<void> use(FoundDevice device) async {
    if (device.id == strap.value?.id) return;
    strap.value = device;
    await _release();
    _search();
  }

  Future<void> forget() async {
    strap.value = null;
    await _release();
    link.value = LinkState.disconnected;
  }

  void dispose() {
    strap.value = null;
    unawaited(_release());
  }

  void _search() {
    final wanted = strap.value;
    if (wanted == null) return;
    var attempt = ++_attempt;
    link.value = LinkState.connecting;
    _scan = _ble.scanForHeartRate().listen(
      (found) {
        if (found.id != wanted.id || attempt != _attempt) return;
        attempt = -1; // Only the first sighting connects.
        unawaited(_connect(wanted.id, ++_attempt));
      },
      onError: (Object error) {
        debugPrint('Looking for the strap failed: $error');
        if (attempt == _attempt) unawaited(_again());
      },
    );
  }

  Future<void> _connect(String id, int attempt) async {
    await _stopScan();
    if (attempt != _attempt) return;
    try {
      final services = await _ble.connect(id);
      _connectedTo = id;
      if (attempt != _attempt) return await _disconnect();
      if (!services.contains(heartRateService)) {
        throw const BleProblem('This device sends no heart rate.');
      }
      _connection = _ble.connectionChanges(id).listen((connected) {
        if (!connected && attempt == _attempt) unawaited(_again());
      });
      final values = await _ble.subscribe(id, heartRateService, heartRateChar);
      if (attempt != _attempt) return;
      _values = values.listen(_onValue);
      link.value = LinkState.connected;
    } catch (error) {
      debugPrint('Connecting to the strap failed: $error');
      if (attempt == _attempt) await _again();
    }
  }

  void _onValue(Uint8List value) {
    bpm.value = parseHeartRate(value);
    _stale?.cancel();
    _stale = Timer(staleAfter, () => bpm.value = null);
  }

  Future<void> _again() async {
    await _release();
    if (strap.value == null) return;
    link.value = LinkState.connecting;
    _retry = Timer(retryAfter, _search);
  }

  /// Lets go of everything belonging to the current attempt.
  Future<void> _release() async {
    _attempt++;
    _retry?.cancel();
    _stale?.cancel();
    bpm.value = null;
    final connection = _connection;
    final values = _values;
    _connection = null;
    _values = null;
    // Nothing waits for these: letting go of the strap must not hang on them.
    unawaited(_stopScan());
    unawaited(connection?.cancel());
    unawaited(values?.cancel());
    await _disconnect();
  }

  Future<void> _stopScan() async {
    final scan = _scan;
    _scan = null;
    await scan?.cancel();
  }

  Future<void> _disconnect() async {
    final id = _connectedTo;
    _connectedTo = null;
    if (id == null) return;
    await _ble.disconnect(id).catchError((Object error) {
      debugPrint('Disconnecting the strap failed: $error');
    });
  }
}
