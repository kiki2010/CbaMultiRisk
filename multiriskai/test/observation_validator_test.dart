
import 'package:flutter_test/flutter_test.dart';

import '../lib/models/weather/weather_observation.dart';
import '../lib/services/weather/observation_validator.dart';

void main() {
  const validator = ObservationValidator();

  final now = DateTime.utc(2026, 12, 18, 12, 0);

  WeatherObservations createObservation({
    DateTime? observedAtUtc,
    double latitude = -31.42,
    double longitude = -64.50,
    double? temperature = 25,
    double? humidity = 60,
    double? windSpeed = 5,
    double? windDirection = 180,
    double? windGust = 8,
    double? precipitationRate = 0,
    double? precipitationTotal = 0,
    double? pressure = 1013,
  }) {
    return WeatherObservations(
      provider: WeatherProvider.weatherUnderground,
      observedAtUtc:
          observedAtUtc ?? now.subtract(const Duration(minutes: 10)),
      latitude: latitude,
      longitude: longitude,
      temperatureCelsius: temperature,
      humidityPercent: humidity,
      windSpeedMetersPerSecond: windSpeed,
      windDirectionDegrees: windDirection,
      windGustMetersPerSecond: windGust,
      precipitationRateMmPerHour: precipitationRate,
      precipitationTotalMm: precipitationTotal,
      pressureHpa: pressure,
    );
  }

  group('ObservationValidator', () {
    test('accepts a valid observation', () {
      final observation = createObservation();

      expect(
        validator.isValid(observation, nowUtc: now),
        isTrue,
      );
    });

    test('rejects observations older than 30 minutes', () {
      final observation = createObservation(
        observedAtUtc: now.subtract(const Duration(minutes: 31)),
      );

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('accepts observations exactly 30 minutes old', () {
      final observation = createObservation(
        observedAtUtc: now.subtract(const Duration(minutes: 30)),
      );

      expect(
        validator.isValid(observation, nowUtc: now),
        isTrue,
      );
    });

    test('rejects future timestamps', () {
      final observation = createObservation(
        observedAtUtc: now.add(const Duration(minutes: 1)),
      );

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('rejects invalid latitude', () {
      final observation = createObservation(latitude: 91);

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('rejects invalid longitude', () {
      final observation = createObservation(longitude: -181);

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('rejects humidity above 100%', () {
      final observation = createObservation(humidity: 105);

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('rejects negative wind speed', () {
      final observation = createObservation(windSpeed: -1);

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('rejects wind direction above 360 degrees', () {
      final observation = createObservation(windDirection: 361);

      expect(
        validator.isValid(observation, nowUtc: now),
        isFalse,
      );
    });

    test('accepts missing optional variables', () {
      final observation = createObservation(
        temperature: null,
        humidity: null,
        windSpeed: null,
        windDirection: null,
        windGust: null,
        precipitationRate: null,
        precipitationTotal: null,
        pressure: null,
      );

      expect(
        validator.isValid(observation, nowUtc: now),
        isTrue,
      );
    });

    test('accepts zero precipitation and wind speed', () {
      final observation = createObservation(
        windSpeed: 0,
        precipitationRate: 0,
        precipitationTotal: 0,
      );

      expect(
        validator.isValid(observation, nowUtc: now),
        isTrue,
      );
    });
  });
}
