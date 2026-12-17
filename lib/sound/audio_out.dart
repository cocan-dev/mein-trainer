/// The speaker of the phone and the TV, made of the audio package. Sound never
/// gets in the way of a ride: whatever goes wrong here is left unsaid.
library;

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'sound_out.dart';

class AudioOut implements SoundOut {
  AudioOut();

  /// How many short sounds can play over each other.
  static const _voices = 4;

  final _loops = <Sound, AudioPlayer>{};
  final _shots = <AudioPlayer>[];
  late final AudioPlayer _speaker = AudioPlayer();
  int _next = 0;

  /// The ids of the goat's recordings that came with the app.
  Set<String> _recorded = const {};

  /// Sets the sound so that it mixes with the music or the podcast the rider
  /// listens to, and finds out which recordings there are. Safe to skip: the
  /// rest still works.
  Future<void> prepare() async {
    await _quietly(() async {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
            .build(),
      );
    });
    await _quietly(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _recorded = {
        for (final name in manifest.listAssets())
          if (name.startsWith(_voicePath) && name.endsWith(_voiceType))
            name.substring(_voicePath.length, name.length - _voiceType.length),
      };
    });
  }

  static const _voicePath = 'assets/sounds/voice/';
  static const _voiceType = '.m4a';

  static Future<void> _quietly(Future<void> Function() job) async {
    try {
      await job();
    } catch (_) {
      // Not being able to make a sound is not worth a stopped ride.
    }
  }

  @override
  void loop(Sound sound, double volume) {
    final player = _loops[sound];
    if (player != null) {
      unawaited(_quietly(() => player.setVolume(volume)));
      return;
    }
    final fresh = _loops[sound] = AudioPlayer();
    unawaited(
      _quietly(() async {
        await fresh.setReleaseMode(ReleaseMode.loop);
        await fresh.setVolume(volume);
        await fresh.play(AssetSource('sounds/${sound.name}.wav'));
      }),
    );
  }

  @override
  void play(Sound sound, double volume) =>
      _shoot(AssetSource('sounds/${sound.name}.wav'), volume);

  void _shoot(Source source, double volume) {
    if (_shots.length < _voices) _shots.add(AudioPlayer());
    final player = _shots[_next++ % _shots.length];
    unawaited(
      _quietly(() async {
        await player.stop();
        await player.setVolume(volume);
        await player.play(source);
      }),
    );
  }

  @override
  void say(String id, double volume) {
    if (!_recorded.contains(id)) {
      play(Sound.bleat, volume * 0.8);
      return;
    }
    final speaker = _speaker;
    unawaited(
      _quietly(() async {
        await speaker.stop();
        await speaker.setVolume(volume);
        await speaker.play(AssetSource('sounds/voice/$id$_voiceType'));
      }),
    );
  }

  @override
  void silence() {
    for (final player in [..._loops.values, ..._shots, _speaker]) {
      unawaited(_quietly(player.stop));
    }
    _loops.clear();
  }
}
