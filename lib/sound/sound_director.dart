/// Decides what is heard on a ride. It looks at how the ride goes, as often as
/// it is told, and tells the speaker what to play. It makes the same choices
/// on the phone and on the TV, because both give it the same things to look at.
library;

import 'dart:math';

import '../weather/weather.dart';
import 'goat_lines.dart';
import 'sound_out.dart';
import 'sound_settings.dart';

/// How the ride goes at this moment.
class SoundScene {
  const SoundScene({
    required this.kmh,
    this.grade = 0,
    this.tucked = false,
    this.sky,
    this.strength = 1,
    this.night = false,
    this.progress = 0,
    this.riding = true,
    this.gaps = const {},
    this.words,
  });

  final double kmh;

  /// The slope in percent.
  final double grade;
  final bool tucked;

  /// Null without weather.
  final Sky? sky;

  /// 0 to 2.
  final int strength;
  final bool night;

  /// How much of the route is ridden, 0 to 1. Zero for a ride with no end.
  final double progress;

  /// False while paused or over: nothing is heard then.
  final bool riding;

  /// For each other rider, how many meters ahead of this one they are, or
  /// behind with a minus. The key says who.
  final Map<String, double> gaps;

  /// What the coach says now, if the card shows.
  final String? words;
}

class SoundDirector {
  SoundDirector(this.out, {required this.settings, Random? random})
    : _random = random ?? Random();

  final SoundOut out;

  /// What the rider wants, asked for again each time.
  final SoundSettings Function() settings;
  final Random _random;

  /// The least time between two cheers of the crowd, and between two things
  /// the goat says.
  static const cheerGap = 3.0;
  static const voiceGap = 6.0;

  /// How long the background is held down for a voice, and how far.
  static const _duckFor = 2.5;
  static const _duckTo = 0.5;

  /// The slope from which the people at the roadside ring cowbells.
  static const bellsFrom = 7.0;

  /// Closer than this to the rider's own place, a rider is not yet ahead or
  /// behind, so that two riders side by side do not pass each other over and
  /// over.
  static const _side = 2.0;

  final _level = <Sound, double>{};
  final _sent = <Sound, double>{};
  final _of = <String, int>{};
  double _clock = 0;
  double _lastCheer = -100;
  double _lastVoice = -100;
  double _duckUntil = 0;
  double _duck = 1;
  double _nextBell = 0;
  String? _lastWords;
  bool _hushed = true;

  static bool _wet(Sky? sky) => switch (sky) {
    Sky.drizzle ||
    Sky.rain ||
    Sky.freezingRain ||
    Sky.thunder ||
    Sky.hail => true,
    _ => false,
  };

  /// Looks at the ride [dt] seconds after the last look.
  void update(SoundScene scene, double dt) {
    final set = settings();
    if (!set.on || !scene.riding) {
      hush();
      return;
    }
    _hushed = false;
    _clock += dt;
    _watchRiders(scene, set);
    _watchWords(scene, set);
    _bells(scene, set);
    _duck += ((_clock < _duckUntil ? _duckTo : 1.0) - _duck) * min(1.0, dt * 4);
    final speed = (scene.kmh / 55).clamp(0.0, 1.0);
    final wet = _wet(scene.sky);
    final wanted = <Sound, double>{
      if (set.background) ...{
        Sound.wind: pow(speed, 1.3) * (scene.tucked ? 1.25 : 1) * 0.75,
        Sound.hum: (scene.kmh / 45).clamp(0.0, 1.0) * 0.35,
        Sound.birds: wet || scene.night
            ? 0
            : 0.3 * (1 - (scene.kmh / 30).clamp(0.0, 1.0)),
        Sound.rain: wet ? 0.25 + 0.15 * scene.strength : 0,
      },
      if (set.crowd)
        Sound.crowd: ((scene.progress - 0.93) / 0.06).clamp(0.0, 1.0) * 0.6,
    };
    final ease = min(1.0, dt * 1.5);
    for (final sound in [
      Sound.wind,
      Sound.hum,
      Sound.birds,
      Sound.rain,
      Sound.crowd,
    ]) {
      final level = _level[sound] ?? 0;
      final next = level + ((wanted[sound] ?? 0) - level) * ease;
      _level[sound] = next < 0.002 ? 0 : next;
      final volume = (_level[sound]! * set.volume * _duck).clamp(0.0, 1.0);
      final sent = _sent[sound];
      // The speaker is not bothered with changes nobody can hear.
      if (sent == null ? volume > 0.005 : (volume - sent).abs() > 0.01) {
        _sent[sound] = volume;
        out.loop(sound, volume);
      }
    }
  }

  /// Stops all sound at once, as a pause does.
  void hush() {
    if (_hushed) return;
    _hushed = true;
    _level.clear();
    _sent.clear();
    _duck = 1;
    out.silence();
  }

  void _watchRiders(SoundScene scene, SoundSettings set) {
    for (final MapEntry(:key, :value) in scene.gaps.entries) {
      final side = value > _side
          ? 1
          : value < -_side
          ? -1
          : null;
      if (side == null) continue;
      final before = _of[key];
      _of[key] = side;
      if (before == null || before == side) continue;
      // From ahead to behind: the rider has gone past.
      final overtook = before > 0;
      if (set.crowd && _clock - _lastCheer >= cheerGap) {
        _lastCheer = _clock;
        out.play(overtook ? Sound.cheer : Sound.whoosh, set.volume);
      }
      if (set.voice) {
        _speakMoment(overtook ? Moment.overtook : Moment.overtaken);
      }
    }
    _of.removeWhere((who, _) => !scene.gaps.containsKey(who));
  }

  void _speakMoment(Moment moment) {
    if (_clock - _lastVoice < voiceGap) return;
    final lines = goatMoments[moment]!;
    _say(momentId(moment, _random.nextInt(lines.length)));
  }

  /// A new card is read out, if the goat has not just spoken.
  void _watchWords(SoundScene scene, SoundSettings set) {
    final words = scene.words;
    if (words == _lastWords) return;
    _lastWords = words;
    if (words == null || !set.voice || _clock - _lastVoice < voiceGap) return;
    _say(wordsId(words));
  }

  void _say(String id) {
    _lastVoice = _clock;
    _duckUntil = _clock + _duckFor;
    out.say(id, settings().volume);
  }

  /// People at the roadside ring cowbells on a steep climb, now and then.
  void _bells(SoundScene scene, SoundSettings set) {
    if (!set.crowd || scene.grade < bellsFrom || scene.kmh < 3) {
      _nextBell = _clock + 3;
      return;
    }
    if (_clock < _nextBell) return;
    _nextBell = _clock + 4 + _random.nextDouble() * 5;
    out.play(Sound.cowbell, set.volume * 0.6);
  }
}
