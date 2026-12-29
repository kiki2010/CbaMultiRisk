/*
FWI Calculator
  File Location: lib/risk/fire/fwi_calculator.dart

Made by Kiki!
*/
import 'dart:math' as math;

import 'models/fire_risk_input.dart';

// Codigos de Humedad que deben conservarse entre días
class FwiMoistureCodes {
  final double ffmc;
  final double dmc;
  final double dc;

  const FwiMoistureCodes ({
    required this.dmc,
    required this.ffmc,
    required this.dc,
  });
}

// Resultado del calculo del sitema FWI.
class FwiDailyResult {
  final FwiMoistureCodes moistureCodes;
  final double isi;
  final double bui;
  final double fwi;

  const FwiDailyResult({
    required this.moistureCodes,
    required this.isi,
    required this.bui,
    required this.fwi,
  });
}

// Calculamos los codigos de humedad! 
class FwiCalculator {
  FwiMoistureCodes calculateMoistureCodes({
    required FireWeatherDailyRecord weather,
    required FwiMoistureCodes previous,
    required double latitude, 
  }) {
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError('Latitud fuera de rango');
    }

    if (!previous.ffmc.isFinite || previous.ffmc < 0 || previous.ffmc > 101 || !previous.dmc.isFinite || previous.dmc < 0 || !previous.dc.isFinite || previous.dc < 0) {
      throw ArgumentError('Codigos FWI anteriores invalidos');
    }

    final temperature = weather.temperatureCelsius;
    final humidity = weather.relativeHumidityPercent;
    final wind = weather.windSpeedKmh;
    final rain = weather.precipitation24hMm;
    final month = weather.observedAtUtc.month;

    if (!temperature.isFinite || !humidity.isFinite || !rain.isFinite || !wind.isFinite || humidity < 0 || humidity > 100 || wind < 0 || rain < 0) {
      throw ArgumentError('Datos meteorologicos invalidos');
    }

    final dmc = _calculateDmc(previous.dmc, temperature, humidity, rain, latitude, month);

    final ffmc = _calculateFfmc(previous.ffmc, temperature, humidity, wind, rain);

    final dc = _calculateDc(previous.dc, temperature, rain, latitude, month);
    
    return FwiMoistureCodes(dmc: dmc, ffmc: ffmc, dc: dc);
  }

    // Calculo DMC
  double _calculateDmc(double previous, double temperature, double humidity, double rain, double latitude, int month) {
    final temp = math.max(temperature, -1.1);

    final dayLength = _dmcDayLength(latitude, month);

    final dryingRate = 1.894 * (temp + 1.1) * (100 - humidity) * dayLength * 0.0001;

    double moistureCode = previous;

    if (rain > 1.5) {
      final effectiveRain = rain;
      final netRain = 0.92 * effectiveRain - 1.27;

      final safePrevious = math.max(previous, 0.0001);

      final initialMoisture = 20 + 280 / math.exp(0.023 * safePrevious);

      double coefficient;

      if (safePrevious <= 33) {
        coefficient = 100 / (0.5 + 0.3 * safePrevious);
      } else if (safePrevious <= 65) {
        coefficient = 14 - 1.3 * math.log(safePrevious);
      } else {
        coefficient = 6.2 * math.log(safePrevious) - 17.2;
      }

      final moistureAfterRain = initialMoisture + 1000 * netRain / (48.77 + coefficient * netRain);

      moistureCode = 43.43 * (5.6348 - math.log(moistureAfterRain));
    }

    return math.max(0, moistureCode + dryingRate).toDouble();
  }

  double _dmcDayLength(double latitude, int month) {
    const north46 = [
      6.5, 7.5, 9.0, 12.8, 13.9, 13.9,
      12.4, 10.9, 9.4, 8.0, 7.0, 6.0,
    ];

    const north20 = [
      7.9, 8.4, 8.9, 9.5, 9.9, 10.2,
      10.1, 9.7, 9.1, 8.6, 8.1, 7.8,
    ];

    const south20 = [
      10.1, 9.6, 9.1, 8.5, 8.1, 7.8,
      7.9, 8.3, 8.9, 9.4, 9.9, 10.2,
    ];

    const south40 = [
      11.5, 10.5, 9.2, 7.9, 6.8, 6.2,
      6.5, 7.4, 8.7, 10.0, 11.2, 11.8,
    ];

    if (latitude > 30) return north46[month - 1];
    if (latitude > 10) return north20[month - 1];
    if (latitude >= -10) return 9.0;
    if (latitude > -30) return south20[month - 1];

    return south40[month - 1];
  }

  // calcular FFMC
  double _calculateFfmc(
    double previous,
    double temperature,
    double humidity,
    double wind,
    double rain,
  ) {
    final rh = humidity.clamp(0.1, 99.9999).toDouble();
    const double _ffmcCoefficient = 147.2;

    double moisture = _ffmcCoefficient * (101 - previous) / (59.5 + previous);

    if (rain > 0.5) {
      final effectiveRain = rain - 0.5;

      if (moisture > 150) {
        moisture += 0.0015 * (moisture - 150) * (moisture - 150) * math.sqrt(effectiveRain);
      }

      moisture += 42.5 * effectiveRain * math.exp(-100 / (251 - moisture)) * (1 - math.exp(-6.93 / effectiveRain));
    }

    moisture = moisture.clamp(0, 250).toDouble();

    final equilibriumDry = 0.942 * math.pow(rh, 0.679) + 11 * math.exp((rh - 100) / 10) + 0.18 * (21.1 - temperature) * (1 - 1 / (rh * 0.115));

    final equilibriumWet = 0.618 * math.pow(rh, 0.753) + 10 * math.exp((rh - 100) / 10) + 0.18 * (21.1 - temperature) * (1 - 1 / (rh * 0.115));

    double rate = 0;

    if (moisture < equilibriumWet) {
      rate = 0.424 * (1 - math.pow((100 - rh) / 100, 1.7)) + 0.0694 * wind * (1 - math.pow((100 - rh) / 100, 8));
    }

    double x = rate * 0.581 * math.exp(0.0365 * temperature);

    double adjustedMoisture = moisture;

    if (moisture < equilibriumWet) {
      adjustedMoisture = equilibriumWet - (equilibriumWet - moisture) / math.pow(10, x);
    }

    if (moisture > equilibriumDry) {
      rate = 0.424 * (1 - math.pow(rh / 100, 1.7)) + 0.0694 * wind * (1 - math.pow(rh / 100, 8));

      x = rate * 0.581 * math.exp(0.0365 * temperature);

      adjustedMoisture = equilibriumDry + (moisture - equilibriumDry) / math.pow(10, x);
    }

    final result = 59.5 * (250 - adjustedMoisture) / (_ffmcCoefficient + adjustedMoisture);

    return result.clamp(0, 101).toDouble();
  }

  // Calcular DC
  double _calculateDc(
    double previous,
    double temperature,
    double rain,
    double latitude,
    int month,
  ) {
    final temp = math.max(temperature, -2.8);

    final dayLengthFactor = _dcDayLength(latitude, month);

    final potentialEvapotranspiration = math.max(0.0, 0.36 * (temp + 2.8) + dayLengthFactor).toDouble();

    double droughtCode = previous;

    if (rain > 2.8) {
      final effectiveRain = rain;
      final netRain = 0.83 * effectiveRain - 1.27;
      final moisture = 800 * math.exp(-previous / 400);
      final adjustedDrought = 400 * math.log(800 / (moisture + 3.937 * netRain),);
      droughtCode = math.max(0, adjustedDrought);
    }

    return math.max(0, droughtCode + potentialEvapotranspiration).toDouble();
  }

  double _dcDayLength(double latitude, int month) {
    const north20 = [
      -1.6, -1.6, -1.6, 0.9, 3.8, 5.8,
      6.4, 5.0, 2.4, 0.4, -1.6, -1.6,
    ];

    const south20 = [
      6.4, 5.0, 2.4, 0.4, -1.6, -1.6,
      -1.6, -1.6, -1.6, 0.9, 3.8, 5.8,
    ];

    if (latitude <= -20) return south20[month - 1];
    if (latitude <= 20) return 1.4;

    return north20[month - 1];
  }
}