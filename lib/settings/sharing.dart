/// What the rider lets the app send away from the phone.
library;

/// Both are off until the rider turns them on.
class Sharing {
  const Sharing({this.weather = false, this.tv = false});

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

  /// What is not written down stays off.
  factory Sharing.fromText(String text) {
    final on = <String>{};
    for (final line in text.split('\n')) {
      final at = line.indexOf('=');
      if (at > 0 && line.substring(at + 1).trim() == 'on') {
        on.add(line.substring(0, at));
      }
    }
    return Sharing(weather: on.contains('weather'), tv: on.contains('tv'));
  }
}
