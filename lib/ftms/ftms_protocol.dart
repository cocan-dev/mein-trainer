import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ble/ble_transport.dart';
import '../trainer/trainer_protocol.dart';
import 'ftms.dart';

/// Trainers that speak the standard Fitness Machine Service.
class FtmsProtocol extends TrainerProtocol {
  FtmsProtocol({
    required super.ble,
    required super.deviceId,
    required super.onData,
    required this.onControlLost,
    required this.responseTimeout,
  });

  final void Function() onControlLost;
  final Duration responseTimeout;

  Completer<CommandResponse>? _pending;
  int? _pendingOp;
  bool _hasControl = false;

  @override
  Future<void> open() async {
    step = 'listening for trainer answers';
    await listen(ftmsService, controlPointChar, _onResponse, indications: true);
    step = 'listening for live data';
    await listen(ftmsService, indoorBikeDataChar, (bytes) {
      final data = parseBikeData(bytes);
      if (data != null) onData(data);
    });
    try {
      await listen(ftmsService, machineStatusChar, _onStatus);
    } catch (_) {
      // Status only helps to notice lost control; riding works without it.
    }
    step = 'asking for control';
    await _takeControl();
  }

  @override
  Future<void> setSlope(double percent, {double headwindKmh = 0}) => _command(
    Command.simulation(gradePercent: percent, windSpeedMs: headwindKmh / 3.6),
    'Slope',
  );

  @override
  Future<void> setTargetPower(int watts) =>
      _command(Command.targetPower(watts), 'Target power');

  Future<void> _command(Uint8List command, String what) async {
    if (!_hasControl) await _takeControl();
    var result = await _send(command);
    if (result == CommandResult.controlNotPermitted) {
      await _takeControl();
      result = await _send(command);
    }
    if (result != CommandResult.success) {
      throw BleProblem(
        'The trainer did not accept the ${what.toLowerCase()}. Try again.',
        details: '$what rejected: ${result.name}',
      );
    }
  }

  @override
  void close() {
    super.close();
    _hasControl = false;
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(const BleProblem('Connection closed.'));
    }
  }

  Future<CommandResult> _send(Uint8List command) async {
    final response = Completer<CommandResponse>();
    _pending = response;
    _pendingOp = command.first;
    // Listen for the timeout before writing: the answer can beat the write.
    final answer = response.future.timeout(responseTimeout);
    answer.ignore();
    try {
      await ble.write(deviceId, ftmsService, controlPointChar, command);
      return (await answer).result;
    } finally {
      _pending = null;
    }
  }

  Future<void> _takeControl() async {
    final result = await _send(Command.requestControl());
    if (result != CommandResult.success) {
      throw const BleProblem(
        'The trainer refused control. Close other training apps and try again.',
      );
    }
    _hasControl = true;
    // Some trainers reject or ignore "start"; riding works without it.
    try {
      await _send(Command.start());
    } on TimeoutException {
      debugPrint('The trainer did not answer "start".');
    }
  }

  void _onResponse(Uint8List bytes) {
    final response = parseCommandResponse(bytes);
    if (response == null || response.opCode != _pendingOp) return;
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete(response);
  }

  void _onStatus(Uint8List bytes) {
    if (bytes.isNotEmpty && bytes.first == statusControlLost) {
      _hasControl = false;
      onControlLost();
    }
  }
}
