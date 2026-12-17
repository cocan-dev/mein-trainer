/// The way sound leaves the app. The director decides what is heard; this is
/// the speaker, so that tests can stand in for it.
library;

/// Every sound the app has, by the name of its file in the sound pack (`assets/soundpack`).
enum Sound {
  /// Beds: they play on and on, louder or softer.
  wind,
  hum,
  birds,
  rain,
  crowd,

  /// Short ones: they play once.
  cowbell,
  cheer,
  whoosh,
  bleat,
}

abstract interface class SoundOut {
  /// Starts [sound] over and over if it does not play yet, and sets how loud
  /// it is, 0 to 1.
  void loop(Sound sound, double volume);

  /// Plays [sound] once, on top of what plays.
  void play(Sound sound, double volume);

  /// The goat says the line with this id. Without a recording of it, the goat
  /// bleats instead.
  void say(String id, double volume);

  /// Stops everything.
  void silence();
}

/// A speaker that makes no sound, for a ride without one.
class NoSound implements SoundOut {
  const NoSound();

  @override
  void loop(Sound sound, double volume) {}

  @override
  void play(Sound sound, double volume) {}

  @override
  void say(String id, double volume) {}

  @override
  void silence() {}
}
