/*
Weather Underground Observation Parser (current + history)
  File location: ../lib/services/wu_observation_parser.dart
  23 / 12 / 2026
*/
import '../../models/weather/station_models.dart';
import '../../models/weather/weather_observation.dart';

WeatherObservations? parseLatestObservation(
  Map<String, dynamic> json,
  WeatherStation station, {
  required DateTime nowUtc,
}) {
  final items = json['observations'];
  if (items is! List) return null;

  WeatherObservations? best;

  for (final item in items.whereType<Map<String, dynamic>>()) {
    final raw = item['obsTimeUtc'];
    final time = raw is String ? DateTime.tryParse(raw)?.toUtc() : null;

    if (time == null || time.isAfter(nowUtc.add(const Duration(minutes: 5)))) {
      continue;
    }
    if (best != null && !time.isAfter(best.observedAtUtc)) continue;

    final rawMetric = item['metric'];
    final metric = rawMetric is Map<String, dynamic> ? rawMetric : const {};


    final temp = _num(metric['temp'] ?? metric['tempAvg'], -90, 65);
    final humidity = _num(item['humidity'] ?? item['humidityAvg'], 0, 100);
    final wind = _num(metric['windSpeed'] ?? metric['windspeedAvg'], 0, 360);
    final direction = _num(item['winddir'] ?? item['winddirAvg'], 0, 360);
    final gust = _num(metric['windGust'] ?? metric['windgustHigh'], 0, 540);
    final rate = _num(metric['precipRate'], 0, 1000);
    final total = _num(metric['precipTotal'], 0, 10000);
    final pressure =
        _num(metric['pressure'] ?? metric['pressureMax'], 800, 1100);

    if ([temp, humidity, wind, direction, gust, rate, total, pressure]
        .every((v) => v == null)) {
      continue;
    }

    best = WeatherObservations(
      provider: WeatherProvider.weatherUnderground,
      observedAtUtc: time,
      retrievedAtUtc: nowUtc,
      latitude: _num(item['lat'], -90, 90) ?? station.latitude,
      longitude: _num(item['lon'], -180, 180) ?? station.longitude,
      temperatureCelsius: temp,
      humidityPercent: humidity,
      windSpeedMetersPerSecond: wind == null ? null : wind / 3.6,
      windDirectionDegrees: direction,
      windGustMetersPerSecond: gust == null ? null : gust / 3.6,
      precipitationRateMmPerHour: rate,
      precipitationTotalMm: total,
      pressureHpa: pressure,
    );
  }

  return best;
}

double? _num(dynamic value, double min, double max) {
  final n = value is num
      ? value.toDouble()
      : value is String
          ? double.tryParse(value.trim())
          : null;
  return n != null && n.isFinite && n >= min && n <= max ? n : null;
}