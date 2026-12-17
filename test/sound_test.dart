import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/sound/goat_lines.dart';
import 'package:mein_trainer/sound/sound_director.dart';
import 'package:mein_trainer/sound/sound_out.dart';
import 'package:mein_trainer/sound/sound_settings.dart';
import 'package:mein_trainer/weather/weather.dart';

class _Speaker implements SoundOut {
  final loops = <Sound, double>{};
  final shots = <Sound>[];
  final said = <String>[];
  var silenced = 0;

  @override
  void loop(Sound sound, double volume) => loops[sound] = volume;

  @override
  void play(Sound sound, double volume) => shots.add(sound);

  @override
  void say(String id, double volume) => said.add(id);

  @override
  void silence() {
    silenced++;
    loops.clear();
  }

  double level(Sound sound) => loops[sound] ?? 0;
}

({_Speaker speaker, SoundDirector director, SoundSettings Function() set})
_rig([SoundSettings settings = const SoundSettings()]) {
  final speaker = _Speaker();
  var current = settings;
  final director = SoundDirector(
    speaker,
    settings: () => current,
    random: Random(1),
  );
  return (speaker: speaker, director: director, set: () => current);
}

/// Looks at the same scene for [seconds], four times a second.
void _ride(SoundDirector director, SoundScene scene, double seconds) {
  for (var t = 0.0; t < seconds; t += 0.25) {
    director.update(scene, 0.25);
  }
}

void main() {
  group('settings', () {
    test('everything is on until the rider says otherwise', () {
      const settings = SoundSettings();
      expect(settings.on && settings.background && settings.crowd, isTrue);
      expect(settings.voice, isTrue);
      expect(settings.playOn, PlayOn.auto);
    });

    test('are kept as text and read back', () {
      const settings = SoundSettings(
        on: false,
        volume: 0.35,
        playOn: PlayOn.tv,
        background: false,
        crowd: false,
        voice: false,
      );
      expect(SoundSettings.fromText(settings.toText()), settings);
    });

    test('what is missing or broken stays as it is by default', () {
      expect(SoundSettings.fromText(''), const SoundSettings());
      expect(
        SoundSettings.fromText('volume=loud\nplayOn=fridge\nnonsense'),
        const SoundSettings(),
      );
      expect(SoundSettings.fromText('volume=7').volume, 1);
    });

    test('one device plays: the TV when it is connected', () {
      const auto = SoundSettings();
      expect(auto.phonePlays(tvConnected: false), isTrue);
      expect(auto.phonePlays(tvConnected: true), isFalse);
      expect(auto.tvQuiet, isFalse);
    });

    test('the rider can make the phone play even with a TV', () {
      const phone = SoundSettings(playOn: PlayOn.phone);
      expect(phone.phonePlays(tvConnected: true), isTrue);
      expect(phone.tvQuiet, isTrue);
    });

    test('the rider can keep the sound off the phone', () {
      const tv = SoundSettings(playOn: PlayOn.tv);
      expect(tv.phonePlays(tvConnected: false), isFalse);
      expect(tv.phonePlays(tvConnected: true), isFalse);
      expect(tv.tvQuiet, isFalse);
    });

    test('off is off on both', () {
      const off = SoundSettings(on: false);
      expect(off.phonePlays(tvConnected: false), isFalse);
      expect(off.tvQuiet, isTrue);
    });
  });

  group('the background', () {
    test('the wind rises with speed and is loudest when tucked', () {
      final slow = _rig();
      _ride(slow.director, const SoundScene(kmh: 12), 10);
      final fast = _rig();
      _ride(fast.director, const SoundScene(kmh: 45), 10);
      final tucked = _rig();
      _ride(tucked.director, const SoundScene(kmh: 45, tucked: true), 10);
      expect(
        fast.speaker.level(Sound.wind),
        greaterThan(slow.speaker.level(Sound.wind)),
      );
      expect(
        tucked.speaker.level(Sound.wind),
        greaterThan(fast.speaker.level(Sound.wind)),
      );
      expect(tucked.speaker.level(Sound.wind), lessThanOrEqualTo(1));
    });

    test('it comes in gently, not at once', () {
      final rig = _rig();
      rig.director.update(const SoundScene(kmh: 40), 0.25);
      final first = rig.speaker.level(Sound.wind);
      _ride(rig.director, const SoundScene(kmh: 40), 10);
      expect(first, lessThan(rig.speaker.level(Sound.wind) / 2));
    });

    test('birds sing in dry weather at a quiet pace, and not in rain', () {
      final dry = _rig();
      _ride(dry.director, const SoundScene(kmh: 8, sky: Sky.clear), 10);
      expect(dry.speaker.level(Sound.birds), greaterThan(0.1));
      expect(dry.speaker.level(Sound.rain), 0);
      final wet = _rig();
      _ride(wet.director, const SoundScene(kmh: 8, sky: Sky.rain), 10);
      expect(wet.speaker.level(Sound.birds), 0);
      expect(wet.speaker.level(Sound.rain), greaterThan(0.2));
      final night = _rig();
      _ride(night.director, const SoundScene(kmh: 8, night: true), 10);
      expect(night.speaker.level(Sound.birds), 0);
    });

    test('birds are drowned out at speed', () {
      final rig = _rig();
      _ride(rig.director, const SoundScene(kmh: 40), 10);
      expect(rig.speaker.level(Sound.birds), 0);
    });

    test('the crowd grows near the finish and not before', () {
      final early = _rig();
      _ride(early.director, const SoundScene(kmh: 30, progress: 0.5), 10);
      expect(early.speaker.level(Sound.crowd), 0);
      final late = _rig();
      _ride(late.director, const SoundScene(kmh: 30, progress: 0.99), 10);
      expect(late.speaker.level(Sound.crowd), greaterThan(0.3));
    });

    test('the master volume scales it', () {
      final loud = _rig();
      _ride(loud.director, const SoundScene(kmh: 40), 10);
      final soft = _rig(const SoundSettings(volume: 0.2));
      _ride(soft.director, const SoundScene(kmh: 40), 10);
      expect(
        soft.speaker.level(Sound.wind),
        lessThan(loud.speaker.level(Sound.wind) / 2),
      );
    });

    test('the background and the crowd have a switch each', () {
      final rig = _rig(const SoundSettings(background: false));
      _ride(rig.director, const SoundScene(kmh: 40, progress: 0.99), 10);
      expect(rig.speaker.level(Sound.wind), 0);
      expect(rig.speaker.level(Sound.crowd), greaterThan(0));
      final other = _rig(const SoundSettings(crowd: false));
      _ride(other.director, const SoundScene(kmh: 40, progress: 0.99), 10);
      expect(other.speaker.level(Sound.crowd), 0);
      expect(other.speaker.level(Sound.wind), greaterThan(0));
    });

    test('a pause stops it, once, and a new start comes in gently', () {
      final rig = _rig();
      _ride(rig.director, const SoundScene(kmh: 40), 10);
      _ride(rig.director, const SoundScene(kmh: 0, riding: false), 3);
      expect(rig.speaker.silenced, 1);
      expect(rig.speaker.loops, isEmpty);
      rig.director.update(const SoundScene(kmh: 40), 0.25);
      expect(rig.speaker.level(Sound.wind), lessThan(0.15));
    });

    test('switched off, nothing plays', () {
      final rig = _rig(const SoundSettings(on: false));
      _ride(rig.director, const SoundScene(kmh: 40, grade: 9), 30);
      expect(rig.speaker.loops, isEmpty);
      expect(rig.speaker.shots, isEmpty);
    });

    test('changes nobody can hear are not sent to the speaker', () {
      final rig = _rig();
      _ride(rig.director, const SoundScene(kmh: 40), 30);
      final counted = _Counting();
      final director = SoundDirector(
        counted,
        settings: () => const SoundSettings(),
      );
      _ride(director, const SoundScene(kmh: 40), 30);
      final before = counted.calls;
      _ride(director, const SoundScene(kmh: 40), 30);
      expect(counted.calls, before);
    });
  });

  group('riders going by', () {
    SoundScene gaps(Map<String, double> gaps) =>
        SoundScene(kmh: 30, gaps: gaps);

    test('a cheer when the rider passes somebody', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': 20}), 0.25);
      rig.director.update(gaps({'tom': -10}), 0.25);
      expect(rig.speaker.shots, [Sound.cheer]);
    });

    test('a whoosh when somebody passes the rider', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': -20}), 0.25);
      rig.director.update(gaps({'tom': 10}), 0.25);
      expect(rig.speaker.shots, [Sound.whoosh]);
    });

    test('riders side by side do not pass each other again and again', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': 20}), 0.25);
      rig.director.update(gaps({'tom': -10}), 0.25);
      for (var i = 0; i < 40; i++) {
        rig.director.update(gaps({'tom': i.isEven ? 1.5 : -1.5}), 0.25);
      }
      expect(rig.speaker.shots, [Sound.cheer]);
    });

    test('the start does not count: nobody has passed yet', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': 0}), 0.25);
      rig.director.update(gaps({'tom': 5}), 0.25);
      rig.director.update(gaps({'tom': 12}), 0.25);
      expect(rig.speaker.shots, isEmpty);
    });

    test('two riders in a row do not make two cheers on top of each other', () {
      final rig = _rig();
      rig.director.update(gaps({'a': 20, 'b': 25}), 0.25);
      rig.director.update(gaps({'a': -10, 'b': -8}), 0.25);
      expect(rig.speaker.shots, [Sound.cheer]);
    });

    test('a later one cheers again', () {
      final rig = _rig();
      rig.director.update(gaps({'a': 20, 'b': 25}), 0.25);
      rig.director.update(gaps({'a': -10, 'b': 25}), 0.25);
      _ride(rig.director, gaps({'a': -10, 'b': 25}), 4);
      rig.director.update(gaps({'a': -10, 'b': -9}), 0.25);
      expect(rig.speaker.shots, [Sound.cheer, Sound.cheer]);
    });

    test('the goat shouts a line from the right list', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': 20}), 0.25);
      rig.director.update(gaps({'tom': -10}), 0.25);
      expect(rig.speaker.said, hasLength(1));
      final ids = [
        for (var i = 0; i < goatMoments[Moment.overtook]!.length; i++)
          momentId(Moment.overtook, i),
      ];
      expect(ids, contains(rig.speaker.said.single));
    });

    test('and from the other list when the rider is passed', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': -20}), 0.25);
      rig.director.update(gaps({'tom': 10}), 0.25);
      expect(rig.speaker.said.single, startsWith('overtaken_'));
    });

    test('the goat does not talk over himself', () {
      final rig = _rig();
      rig.director.update(gaps({'a': 20, 'b': 20}), 0.25);
      rig.director.update(gaps({'a': -10, 'b': 20}), 0.25);
      _ride(rig.director, gaps({'a': -10, 'b': 20}), 3.5);
      rig.director.update(gaps({'a': -10, 'b': -10}), 0.25);
      // The cheer may come again; the goat has spoken a moment ago.
      expect(rig.speaker.said, hasLength(1));
    });

    test('the voice and the crowd have a switch each', () {
      final quiet = _rig(const SoundSettings(voice: false));
      quiet.director.update(gaps({'tom': 20}), 0.25);
      quiet.director.update(gaps({'tom': -10}), 0.25);
      expect(quiet.speaker.said, isEmpty);
      expect(quiet.speaker.shots, [Sound.cheer]);
      final noCrowd = _rig(const SoundSettings(crowd: false));
      noCrowd.director.update(gaps({'tom': 20}), 0.25);
      noCrowd.director.update(gaps({'tom': -10}), 0.25);
      expect(noCrowd.speaker.shots, isEmpty);
      expect(noCrowd.speaker.said, hasLength(1));
    });

    test('a rider who leaves the field is forgotten', () {
      final rig = _rig();
      rig.director.update(gaps({'tom': 20}), 0.25);
      rig.director.update(gaps({}), 0.25);
      rig.director.update(gaps({'tom': -10}), 0.25);
      expect(rig.speaker.shots, isEmpty);
    });
  });

  group('the goat reads the coach', () {
    test('a new card is spoken, by the id of its words', () {
      final rig = _rig();
      rig.director.update(const SoundScene(kmh: 20), 0.25);
      rig.director.update(
        const SoundScene(kmh: 20, words: 'Steady now. Find your rhythm.'),
        0.25,
      );
      expect(rig.speaker.said, ['steady-now-find-your-rhythm']);
    });

    test('the same card is spoken once', () {
      final rig = _rig();
      _ride(
        rig.director,
        const SoundScene(kmh: 20, words: 'Strong legs today.'),
        4,
      );
      expect(rig.speaker.said, ['strong-legs-today']);
    });

    test('a card is not spoken over another line', () {
      final rig = _rig();
      rig.director.update(const SoundScene(kmh: 20, words: 'One.'), 0.25);
      rig.director.update(const SoundScene(kmh: 20, words: 'Two.'), 0.25);
      expect(rig.speaker.said, ['one']);
    });

    test('and not at all when the voice is off', () {
      final rig = _rig(const SoundSettings(voice: false));
      rig.director.update(const SoundScene(kmh: 20, words: 'One.'), 0.25);
      expect(rig.speaker.said, isEmpty);
    });

    test('the background gives way to a voice and comes back', () {
      final rig = _rig();
      _ride(rig.director, const SoundScene(kmh: 40), 10);
      final before = rig.speaker.level(Sound.wind);
      _ride(rig.director, const SoundScene(kmh: 40, words: 'Go!'), 2);
      expect(rig.speaker.level(Sound.wind), lessThan(before * 0.75));
      _ride(rig.director, const SoundScene(kmh: 40, words: 'Go!'), 6);
      expect(rig.speaker.level(Sound.wind), closeTo(before, 0.05));
    });

    test('ids are the words, lower case, with dashes', () {
      expect(wordsId('Legs up. Let’s go.'), 'legs-up-let-s-go');
      expect(wordsId('  500 to go!  '), '500-to-go');
      expect(wordsId('a' * 100).length, 60);
    });
  });

  group('cowbells', () {
    test('ring now and then on a steep climb', () {
      final rig = _rig();
      _ride(rig.director, const SoundScene(kmh: 8, grade: 9), 60);
      final bells = rig.speaker.shots.where((s) => s == Sound.cowbell).length;
      expect(bells, inInclusiveRange(5, 15));
    });

    test('not on the flat, and not when the crowd is off', () {
      final flat = _rig();
      _ride(flat.director, const SoundScene(kmh: 30, grade: 1), 60);
      expect(flat.speaker.shots, isEmpty);
      final off = _rig(const SoundSettings(crowd: false));
      _ride(off.director, const SoundScene(kmh: 8, grade: 9), 60);
      expect(off.speaker.shots, isEmpty);
    });
  });
}

class _Counting extends _Speaker {
  var calls = 0;

  @override
  void loop(Sound sound, double volume) {
    calls++;
    super.loop(sound, volume);
  }
}
