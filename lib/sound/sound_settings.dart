/// What the rider wants to hear, and from which device.
library;

/// Which device makes the sound of a ride.
enum PlayOn {
  /// The one that shows the ride: the TV while it is connected, else the phone.
  auto('Automatic'),
  phone('Phone'),
  tv('TV');

  const PlayOn(this.words);

  final String words;
}

/// Everything is on until the rider turns it off.
class SoundSettings {
  const SoundSettings({
    this.on = true,
    this.volume = 0.8,
    this.playOn = PlayOn.auto,
    this.background = true,
    this.crowd = true,
    this.voice = true,
  });

  /// The master switch.
  final bool on;

  /// 0 to 1. The device's own volume still comes on top.
  final double volume;
  final PlayOn playOn;

  /// Wind, road, birds and rain.
  final bool background;

  /// The crowd, the cowbells and the cheers for a rider passed.
  final bool crowd;

  /// The goat's voice.
  final bool voice;

  /// Whether the phone makes the sound, given whether a TV is connected.
  bool phonePlays({required bool tvConnected}) =>
      on &&
      switch (playOn) {
        PlayOn.auto => !tvConnected,
        PlayOn.phone => true,
        PlayOn.tv => false,
      };

  /// Whether the TV is to stay quiet. It plays whenever it is shown the ride,
  /// unless the rider wants the sound on the phone, or none at all.
  bool get tvQuiet => !on || playOn == PlayOn.phone;

  SoundSettings copyWith({
    bool? on,
    double? volume,
    PlayOn? playOn,
    bool? background,
    bool? crowd,
    bool? voice,
  }) => SoundSettings(
    on: on ?? this.on,
    volume: volume ?? this.volume,
    playOn: playOn ?? this.playOn,
    background: background ?? this.background,
    crowd: crowd ?? this.crowd,
    voice: voice ?? this.voice,
  );

  @override
  bool operator ==(Object other) =>
      other is SoundSettings &&
      other.on == on &&
      other.volume == volume &&
      other.playOn == playOn &&
      other.background == background &&
      other.crowd == crowd &&
      other.voice == voice;

  @override
  int get hashCode => Object.hash(on, volume, playOn, background, crowd, voice);

  /// One `name=value` line for each.
  String toText() => [
    'on=${on ? 'on' : 'off'}',
    'volume=${volume.toStringAsFixed(2)}',
    'playOn=${playOn.name}',
    'background=${background ? 'on' : 'off'}',
    'crowd=${crowd ? 'on' : 'off'}',
    'voice=${voice ? 'on' : 'off'}',
  ].join('\n');

  /// What is not written down, or not understood, stays as it is by default.
  factory SoundSettings.fromText(String text) {
    final values = <String, String>{};
    for (final line in text.split('\n')) {
      final at = line.indexOf('=');
      if (at > 0) values[line.substring(0, at)] = line.substring(at + 1).trim();
    }
    bool flag(String name) => values[name] != 'off';
    const standard = SoundSettings();
    return SoundSettings(
      on: flag('on'),
      volume: (double.tryParse(values['volume'] ?? '') ?? standard.volume)
          .clamp(0.0, 1.0),
      playOn: PlayOn.values.firstWhere(
        (p) => p.name == values['playOn'],
        orElse: () => standard.playOn,
      ),
      background: flag('background'),
      crowd: flag('crowd'),
      voice: flag('voice'),
    );
  }
}
