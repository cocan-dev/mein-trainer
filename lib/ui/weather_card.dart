import 'package:material_ui/material_ui.dart';

import '../weather/weather.dart';

const _quiet = Color(0xffc9c6e8);

/// The wind as the rider meets it, the temperature and the sky, over the road.
/// A tap switches the weather off for this ride, and on again.
class WeatherCard extends StatelessWidget {
  const WeatherCard({
    super.key,
    required this.weather,
    required this.heading,
    required this.off,
    required this.onTap,
  });

  final Weather weather;

  /// The way the road points, in radians clockwise from north.
  final double heading;
  final bool off;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final side = weather.side(heading);
    final color = switch (side) {
      WindSide.head => const Color(0xffffb066),
      WindSide.tail => const Color(0xff6ee7b0),
      WindSide.side || WindSide.calm => _quiet,
    };
    final wind = '${weather.windKmh.round()} km/h';
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 12, 5),
          decoration: BoxDecoration(
            color: const Color(0xee11132a),
            borderRadius: BorderRadius.circular(16),
          ),
          child: off
              ? const Text(
                  'Weather off · tap to switch on',
                  style: TextStyle(fontSize: 13, color: _quiet),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          if (side == WindSide.calm)
                            const Icon(Icons.air, size: 20, color: _quiet)
                          else
                            // Up is the way you ride.
                            Transform.rotate(
                              angle: weather.blows(heading),
                              child: Icon(
                                Icons.arrow_upward,
                                size: 22,
                                color: color,
                              ),
                            ),
                          Text(
                            side.words,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: side == WindSide.calm
                                  ? Colors.white
                                  : color,
                            ),
                          ),
                          Text(
                            '$wind · ${weather.temperature.round()}° · '
                            '${weather.words}',
                            style: const TextStyle(fontSize: 14, color: _quiet),
                          ),
                        ],
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (side != WindSide.calm)
                            TextSpan(
                              text: '${side.effect}  ·  ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: color,
                              ),
                            ),
                          const TextSpan(text: 'Open-Meteo.com'),
                        ],
                      ),
                      style: const TextStyle(fontSize: 9, color: _quiet),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
