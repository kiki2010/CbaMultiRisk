/*
Si todo falla, open meteo
  30 / 12 / 2026

  MADE BY KIKI :P
*/

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../risk/fire/models/fire_risk_input.dart';

Future<List<FireWeatherDailyRecord>> fetchOpenMeteoHistory(
  http.Client client,
  double lat,
  double lon,
) async {
  final response = await client
      .get(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '$lat',
        'longitude': '$lon',
        'hourly':
            'temperature_2m,relative_humidity_2m,wind_speed_10m,precipitation',
        'past_days': '92',
        'forecast_days': '1',
        'timezone': 'auto',
      }))
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    throw Exception('Open-Meteo HTTP ${response.statusCode}');
  }

  final json = jsonDecode(response.body) as Map<String, dynamic>;
  final offset = Duration(seconds: (json['utc_offset_seconds'] as num).toInt());
  final h = json['hourly'] as Map<String, dynamic>;
  final times = h['time'] as List;
  final temp = h['temperature_2m'] as List;
  final rh = h['relative_humidity_2m'] as List;
  final wind = h['wind_speed_10m'] as List;
  final rain = h['precipitation'] as List;
  final now = DateTime.now().toUtc();
  final records = <FireWeatherDailyRecord>[];

  for (var i = 23; i < times.length; i++) {
    final local = DateTime.parse('${times[i]}Z');
    if (local.hour != 12) continue;
    final utc = local.subtract(offset);
    final last24 = rain.sublist(i - 23, i + 1);
    if (utc.isAfter(now) ||
        temp[i] == null ||
        rh[i] == null ||
        wind[i] == null ||
        last24.contains(null)) {
      continue;
    }
    records.add(FireWeatherDailyRecord(
      observedAtUtc: utc,
      localDate: DateTime.utc(local.year, local.month, local.day),
      temperatureCelsius: (temp[i] as num).toDouble(),
      relativeHumidityPercent: (rh[i] as num).toDouble(),
      windSpeedKmh: (wind[i] as num).toDouble(),
      precipitation24hMm:
          last24.fold(0.0, (sum, v) => sum + (v as num).toDouble()),
    ));
  }
  return records;
}