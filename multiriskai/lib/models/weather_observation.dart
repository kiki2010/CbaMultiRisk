/*
Weather Observations Models
  File location: ../lib/models/weather_observations.dart
  
  Comments:

  18 / 12 / 2026

  Made by 'KIKI' 🌩️
*/

enum WeatherProvider {
  weatherUnderground,
  openWeather,
}

class WeatherObservations {
  final WeatherProvider provider;

  final DateTime observedAtUtc;

  final double latitude;
  final double longitude;

  final double? temperatureCelsius;
  final double? humidityPercent;
  final double? windSpeedMetersPerSecond;
  final double? windDirectionDegrees;
  final double? windGustMetersPerSecond;
  final double? precipitationRateMmPerHour;
  final double? precipitationTotalMm;
  final double? pressureHpa;

  const WeatherObservations({
    required this.provider,
    required this.observedAtUtc,
    required this.latitude,
    required this.longitude,
    this.temperatureCelsius,
    this.humidityPercent,
    this.windSpeedMetersPerSecond,
    this.windDirectionDegrees,
    this.windGustMetersPerSecond,
    this.precipitationRateMmPerHour,
    this.precipitationTotalMm,
    this.pressureHpa
  });
}