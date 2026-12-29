/*
Fire input Model
MultiRisk AI --> Fire Risk Engine

  File location: lib/risk/fire/models/fire_risk_input.dart

MADE BY KIKI! 🖥️
*/
import '../../../models/weather/weather_observation.dart';
import '../../../models/satellite/spectral_index_models.dart';

class FireWeatherDailyRecord {
  final DateTime observedAtUtc;
  final double temperatureCelsius;
  final double relativeHumidityPercent;
  final double windSpeedKmh;
  final double precipitation24hMm;
  final DateTime? localDate;

  DateTime get day =>
      localDate ??
      DateTime.utc(
          observedAtUtc.year, observedAtUtc.month, observedAtUtc.day);

  const FireWeatherDailyRecord({
    this.localDate,
    required this.observedAtUtc,
    required this.temperatureCelsius,
    required this.relativeHumidityPercent,
    required this.windSpeedKmh,
    required this.precipitation24hMm,
  });
}

class NdmiHistorySample {
  final DateTime acquiredAtUtc;
  final double medianNdmi;
  final double validFraction;

  const NdmiHistorySample({
    required this.acquiredAtUtc,
    required this.medianNdmi,
    required this.validFraction,
  });
}

class FireRiskInput {
  final DateTime evaluatedAtUtc;
  final double latitude;
  final double longitude;
  final WeatherObservations? currentWeather;
  final List<FireWeatherDailyRecord> fwiWeatherHistory;
  final Map<SpectralIndexType, SpectralIndexRaster>? spectralRasters;
  final DateTime? spectralAcquiredAtUtc;
  final List<NdmiHistorySample> ndmiHistory;
  final SpectralIndexRaster? nbrRaster;
  final double? gpmPrecipitation24hMm;
  final DateTime? gpmAcquiredAtUtc;
  final double? gpmValidFraction;

  const FireRiskInput({
    required this.evaluatedAtUtc,
    required this.latitude,
    required this.longitude,
    this.currentWeather,
    this.fwiWeatherHistory = const [],
    this.spectralRasters,
    this.spectralAcquiredAtUtc,
    this.ndmiHistory = const [],
    this.nbrRaster,
    this.gpmPrecipitation24hMm,
    this.gpmAcquiredAtUtc,
    this.gpmValidFraction,
  });
}