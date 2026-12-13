/// Weather from Open-Meteo.com: free without a key for apps without ads or
/// subscriptions, data under CC BY 4.0.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'weather.dart';

/// The question to ask about a place. The place is rounded to a tenth of a
/// degree, about 10 km, so that nobody learns where exactly a route runs.
Uri openMeteoUri(double lat, double lon) => Uri.https(
  'api.open-meteo.com',
  '/v1/forecast',
  {
    'latitude': lat.toStringAsFixed(1),
    'longitude': lon.toStringAsFixed(1),
    'current':
        'temperature_2m,weather_code,wind_speed_10m,wind_direction_10m,is_day',
  },
);

/// Null when [body] does not hold all that was asked for.
Weather? parseOpenMeteo(String body) {
  try {
    final answer = jsonDecode(body) as Map<String, dynamic>;
    final now = answer['current'] as Map<String, dynamic>;
    double number(String name) => (now[name] as num).toDouble();
    return Weather.coded(
      number('weather_code').round(),
      temperature: number('temperature_2m'),
      windKmh: number('wind_speed_10m'),
      windFrom: number('wind_direction_10m'),
      night: number('is_day') == 0,
    );
  } catch (error) {
    debugPrint('The weather answer could not be read: $error');
    return null;
  }
}

Future<Weather?> openMeteo(double lat, double lon) async {
  try {
    final answer = await http
        .get(openMeteoUri(lat, lon))
        .timeout(const Duration(seconds: 10));
    return answer.statusCode == 200 ? parseOpenMeteo(answer.body) : null;
  } catch (error) {
    // No internet: the ride goes on without weather.
    debugPrint('Asking for the weather failed: $error');
    return null;
  }
}
