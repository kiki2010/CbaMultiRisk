/*
Observation Validator
  file location: ../lib/services/observation_validator.dart

  18 / 12 / 2026

  MADE BY KIKI :P
*/
import '../../models/weather/weather_observation.dart';

class ObservationValidator {
  static const Duration defaultMaxAge = Duration(minutes: 30);

  const ObservationValidator();

  bool isValid(
    WeatherObservations observation, {
      DateTime? nowUtc,
      Duration maxAge = defaultMaxAge,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final observedAt = observation.observedAtUtc.toUtc();

    if (observedAt.isAfter(now)) {
      return false;
    }

    if (now.difference(observedAt) > maxAge) {
      return false;
    }

    if (!_isValidCoordinate(
      observation.latitude,
      min: -90,
      max: 90,
    )) {
      return false;
    }

    if (!_isValidCoordinate(
      observation.longitude,
      min: -180,
      max: 180,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.temperatureCelsius,
      min: -90,
      max: 65,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.humidityPercent,
      min: 0,
      max: 100,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.windSpeedMetersPerSecond,
      min: 0,
      max: 100,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.windDirectionDegrees,
      min: 0,
      max: 360,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.windGustMetersPerSecond,
      min: 0,
      max: 150,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.precipitationRateMmPerHour,
      min: 0,
      max: 1000,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.precipitationTotalMm,
      min: 0,
      max: 10000,
    )) {
      return false;
    }

    if (!_isWithin(
      observation.pressureHpa,
      min: 800,
      max: 1100,
    )) {
      return false;
    }

    return true;
  }

  bool _isValidCoordinate(
    double value, {
      required double min,
      required double max,
  }) {
    return value.isFinite && value >= min && value <= max;
  }

  bool _isWithin(
    double? value, {
      required double min,
      required double max,
  }) {
    if (value == null) return true;

    return value.isFinite && value >= min && value <= max;
  }
}