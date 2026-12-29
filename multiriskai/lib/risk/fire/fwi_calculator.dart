/*
FWI Calculator
  File Location: lib/risk/fire/fwi_calculator.dart

Made by Kiki!
Ecuaciones: Van Wagner & Pickett (1985), sistema FWI canadiense.
*/
import 'dart:math' as math;

import 'models/fire_risk_input.dart';

class FwiMoistureCodes {
  final double ffmc;
  final double dmc;
  final double dc;

  const FwiMoistureCodes({
    required this.ffmc,
    required this.dmc,
    required this.dc,
  });

  static const standardStart = FwiMoistureCodes(ffmc: 85, dmc: 6, dc: 15);
}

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

class FwiCalculator {
  static const double _ffmcCoefficient = 147.2;

  FwiDailyResult calculateDaily({
    required FireWeatherDailyRecord weather,
    required FwiMoistureCodes previous,
    required double latitude,
  }) {
    final codes = calculateMoistureCodes(
      weather: weather,
      previous: previous,
      latitude: latitude,
    );
    final isi = calculateIsi(codes.ffmc, weather.windSpeedKmh);
    final bui = calculateBui(codes.dmc, codes.dc);

    return FwiDailyResult(
      moistureCodes: codes,
      isi: isi,
      bui: bui,
      fwi: calculateFwi(isi, bui),
    );
  }

  FwiMoistureCodes calculateMoistureCodes({
    required FireWeatherDailyRecord weather,
    required FwiMoistureCodes previous,
    required double latitude,
  }) {
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError('Latitud fuera de rango');
    }

    if (!previous.ffmc.isFinite ||
        previous.ffmc < 0 ||
        previous.ffmc > 101 ||
        !previous.dmc.isFinite ||
        previous.dmc < 0 ||
        !previous.dc.isFinite ||
        previous.dc < 0) {
      throw ArgumentError('Codigos FWI anteriores invalidos');
    }

    final temperature = weather.temperatureCelsius;
    final humidity = weather.relativeHumidityPercent;
    final wind = weather.windSpeedKmh;
    final rain = weather.precipitation24hMm;
    final month = weather.day.month;

    if (!temperature.isFinite ||
        !humidity.isFinite ||
        !rain.isFinite ||
        !wind.isFinite ||
        humidity < 0 ||
        humidity > 100 ||
        wind < 0 ||
        rain < 0) {
      throw ArgumentError('Datos meteorologicos invalidos');
    }

    return FwiMoistureCodes(
      ffmc: _ffmc(previous.ffmc, temperature, humidity, wind, rain),
      dmc: _dmc(previous.dmc, temperature, humidity, rain, latitude, month),
      dc: _dc(previous.dc, temperature, rain, latitude, month),
    );
  }

  double calculateIsi(double ffmc, double windKmh) {
    final m = _ffmcCoefficient * (101 - ffmc) / (59.5 + ffmc);
    final windFunction = math.exp(0.05039 * windKmh);
    final moistureFunction =
        91.9 * math.exp(-0.1386 * m) * (1 + math.pow(m, 5.31) / 4.93e7);
    return 0.208 * windFunction * moistureFunction;
  }

  double calculateBui(double dmc, double dc) {
    if (dmc == 0 && dc == 0) return 0;

    final double bui;
    if (dmc <= 0.4 * dc) {
      bui = 0.8 * dmc * dc / (dmc + 0.4 * dc);
    } else {
      bui = dmc -
          (1 - 0.8 * dc / (dmc + 0.4 * dc)) *
              (0.92 + math.pow(0.0114 * dmc, 1.7));
    }
    return math.max(0.0, bui);
  }

  double calculateFwi(double isi, double bui) {
    final duffFunction = bui <= 80
        ? 0.626 * math.pow(bui, 0.809) + 2
        : 1000 / (25 + 108.64 * math.exp(-0.023 * bui));
    final b = 0.1 * isi * duffFunction;

    if (b <= 1) return b;
    return math.exp(2.72 * math.pow(0.434 * math.log(b), 0.647));
  }

  double _ffmc(
    double previous,
    double temperature,
    double humidity,
    double wind,
    double rain,
  ) {
    var moisture =_ffmcCoefficient * (101 - previous) / (59.5 + previous);

    if (rain > 0.5) {
      final rf = rain - 0.5;
      final mo = moisture;

      moisture = mo +
          42.5 * rf * math.exp(-100 / (251 - mo)) * (1 - math.exp(-6.93 / rf));

      if (mo > 150) {
        moisture += 0.0015 * (mo - 150) * (mo - 150) * math.sqrt(rf);
      }
      moisture = math.min(moisture, 250.0);
    }

    final common = 0.18 * (21.1 - temperature) * (1 - math.exp(-0.115 * humidity));
    final saturation = math.exp((humidity - 100) / 10);
    final equilibriumDry = 0.942 * math.pow(humidity, 0.679) + 11 * saturation + common;
    final equilibriumWet = 0.618 * math.pow(humidity, 0.753) + 10 * saturation + common;

    double logRate(double ratio) =>
        (0.424 * (1 - math.pow(ratio, 1.7)) +
            0.0694 * math.sqrt(wind) * (1 - math.pow(ratio, 8))) *
        0.581 *
        math.exp(0.0365 * temperature);

    var result = moisture;
    if (moisture > equilibriumDry) {
      final k = logRate(humidity / 100);
      result = equilibriumDry + (moisture - equilibriumDry) / math.pow(10, k);
    } else if (moisture < equilibriumWet) {
      final k = logRate((100 - humidity) / 100);
      result = equilibriumWet - (equilibriumWet - moisture) / math.pow(10, k);
    }

    final ffmc = 59.5 * (250 - result) / (_ffmcCoefficient + result);
    return ffmc.clamp(0.0, 101.0).toDouble();
  }

  double _dmc(
    double previous,
    double temperature,
    double humidity,
    double rain,
    double latitude,
    int month,
  ) {
    final temp = math.max(temperature, -1.1);
    final dryingRate = 1.894 *
        (temp + 1.1) *
        (100 - humidity) *
        _dmcDayLength(latitude, month) *
        0.0001;

    var code = previous;

    if (rain > 1.5) {
      final netRain = 0.92 * rain - 1.27;
      final initialMoisture = 20 + 280 / math.exp(0.023 * previous);

      final double b;
      if (previous <= 33) {
        b = 100 / (0.5 + 0.3 * previous);
      } else if (previous <= 65) {
        b = 14 - 1.3 * math.log(previous);
      } else {
        b = 6.2 * math.log(previous) - 17.2;
      }

      final wetMoisture =
          initialMoisture + 1000 * netRain / (48.77 + b * netRain);
      code = math.max(0.0, 244.72 - 43.43 * math.log(wetMoisture - 20));
    }

    return code + dryingRate;
  }

  double _dmcDayLength(double latitude, int month) {
    const north46 = [6.5, 7.5, 9.0, 12.8, 13.9, 13.9, 12.4, 10.9, 9.4, 8.0, 7.0, 6.0];
    const north20 = [7.9, 8.4, 8.9, 9.5, 9.9, 10.2, 10.1, 9.7, 9.1, 8.6, 8.1, 7.8];
    const south20 = [10.1, 9.6, 9.1, 8.5, 8.1, 7.8, 7.9, 8.3, 8.9, 9.4, 9.9, 10.2];
    const south40 = [11.5, 10.5, 9.2, 7.9, 6.8, 6.2, 6.5, 7.4, 8.7, 10.0, 11.2, 11.8];

    if (latitude > 30) return north46[month - 1];
    if (latitude > 10) return north20[month - 1];
    if (latitude > -10) return 9.0;
    if (latitude > -30) return south20[month - 1];
    return south40[month - 1];
  }

  double _dc(
    double previous,
    double temperature,
    double rain,
    double latitude,
    int month,
  ) {
    final temp = math.max(temperature, -2.8);
    final evaporation = math.max(
      0.0,
      0.36 * (temp + 2.8) + _dcDayLength(latitude, month),
    );

    var code = previous;

    if (rain > 2.8) {
      final netRain = 0.83 * rain - 1.27;
      final moisture = 800 * math.exp(-previous / 400);
      code = math.max(
        0.0,
        400 * math.log(800 / (moisture + 3.937 * netRain)),
      );
    }

    return code + 0.5 * evaporation;
  }

  double _dcDayLength(double latitude, int month) {
    const north = [-1.6, -1.6, -1.6, 0.9, 3.8, 5.8, 6.4, 5.0, 2.4, 0.4, -1.6, -1.6];
    const south = [6.4, 5.0, 2.4, 0.4, -1.6, -1.6, -1.6, -1.6, -1.6, 0.9, 3.8, 5.8];

    if (latitude <= -20) return south[month - 1];
    if (latitude <= 20) return 1.4;
    return north[month - 1];
  }
}