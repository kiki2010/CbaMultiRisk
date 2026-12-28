/*
Fire input Model
MultiRisk AI --> Fire Risk Engine

  File location: lib/risk/fire/models/fire_risk_input.dart

MADE BY KIKI! 🖥️
*/

import '../../../models/weather/weather_observation.dart';
import '../../../models/satellite/spectral_index_models.dart';

// Datos necesarios para calcular el FWI
class FireWeatherDailyRecord {
  final DateTime observedAtUtc;

  final double temperatureCelsius;
  final double relativeHumidityPercent;
  final double windSpeedKmh;
  final double precipitation24hMm;

  const FireWeatherDailyRecord({
    required this.observedAtUtc,
    required this.temperatureCelsius,
    required this.relativeHumidityPercent,
    required this.windSpeedKmh,
    required this.precipitation24hMm,
  });
}

// Entrada para el motor de calculo de riesgo de incendios
class FireRiskInput {
  final DateTime evaluatedAtUtc;

  final double latitude;
  final double longitude;

  final WeatherObservations? currentWeather;

  final List<FireWeatherDailyRecord> fwiWeatherHistory;

  final TemporalSpectralComposite? spectralComposite;

  final SpectralIndexRaster? nbrRaster;

  final double? gpmPrecipitation24hMm;

  final DateTime? gpmAcquiredAtUtc;

  final double? gpmValidFraction;

  const FireRiskInput({
    required this.evaluatedAtUtc,
    required this.latitude,
    required this.longitude,
    this.currentWeather,
    this.fwiWeatherHistory  = const [],
    this.nbrRaster,
    this.spectralComposite,
    this.gpmPrecipitation24hMm,
    this.gpmAcquiredAtUtc,
    this.gpmValidFraction,
  });
}
