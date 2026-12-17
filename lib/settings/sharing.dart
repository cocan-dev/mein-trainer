/// What the rider lets the app send away from the phone.
library;

/// Both are on until the rider turns them off.
class Sharing {
  const Sharing({this.weather = true, this.tv = true});

  /// Asking Open-Meteo for the weather at the route.
  final bool weather;

  /// Showing rides on a TV.
  final bool tv;

  Sharing copyWith({bool? weather, bool? tv}) =>
      Sharing(weather: weather ?? this.weather, tv: tv ?? this.tv);

  @override
  bool operator ==(Object other) =>
      other is Sharing && other.weather == weather && other.tv == tv;

  @override
  int get hashCode => Object.hash(weather, tv);

  /// One `name=on` or `name=off` line for each.
  String toText() =>
      'weather=${weather ? 'on' : 'off'}\ntv=${tv ? 'on' : 'off'}';

  /// What is not written down stays on.
  factory Sharing.fromText(String text) {
    final off = <String>{};
    for (final line in text.split('\n')) {
      final at = line.indexOf('=');
      if (at > 0 && line.substring(at + 1).trim() == 'off') {
        off.add(line.substring(0, at));
      }
    }
    return Sharing(weather: !off.contains('weather'), tv: !off.contains('tv'));
  }
}
