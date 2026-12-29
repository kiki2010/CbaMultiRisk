/*
Fire Satellite Analyzer
  File Location: lib/risk/fire/fire_satellite_analyzer.dart
*/

import '../../models/satellite/spectral_index_models.dart';
import 'models/fire_risk_input.dart';

class SatelliteQualityConfig {
  final Duration maxAge;
  final double minValidFraction;
  final int minHistory;
  final int seasonWindowDays;

  const SatelliteQualityConfig({
    this.maxAge = const Duration(days: 30),
    this.minValidFraction = 0.6,
    this.minHistory = 15,
    this.seasonWindowDays = 30,
  });
}

class FireSatelliteAnalysis {
  final double? ndmiMedian;
  final double? drynessPercentile;
  final double? ndviMedian;
  final double validFraction;
  final List<String> warnings;
  final List<String> explanations;

  const FireSatelliteAnalysis({
    this.ndmiMedian,
    this.drynessPercentile,
    this.ndviMedian,
    this.validFraction = 0,
    this.warnings = const [],
    this.explanations = const [],
  });

  bool get available => drynessPercentile != null;
}

class FireSatelliteAnalyzer {
  final SatelliteQualityConfig config;

  const FireSatelliteAnalyzer({this.config = const SatelliteQualityConfig()});

  FireSatelliteAnalysis analyze(FireRiskInput input) {
    FireSatelliteAnalysis unavailable(String reason) =>
        FireSatelliteAnalysis(warnings: ['Satelite no usado: $reason']);

    final composite = input.spectralComposite;
    final acquired = input.spectralAcquiredAtUtc;
    if (composite == null || acquired == null) {
      return unavailable('no hay imagen con fecha.');
    }

    final age = input.evaluatedAtUtc.difference(acquired);
    if (age.isNegative) return unavailable('la fecha de la imagen es futura.');
    if (age > config.maxAge) return unavailable('la imagen es demasiado vieja.');

    final SpectralIndexRaster ndmi;
    final SpectralIndexRaster ndwi;
    final SpectralIndexRaster ndvi;
    try {
      ndmi = composite.rasterFor(SpectralIndexType.ndmi);
      ndwi = composite.rasterFor(SpectralIndexType.ndwi);
      ndvi = composite.rasterFor(SpectralIndexType.ndvi);
    } catch (_) {
      return unavailable('falta algun indice en la composicion.');
    }

    final size = ndmi.width * ndmi.height;
    for (final r in [ndmi, ndwi, ndvi]) {
      if (r.width != ndmi.width ||
          r.height != ndmi.height ||
          r.values.length != size ||
          r.validPixels.length != size) {
        return unavailable('los rasters no coinciden.');
      }
    }

    bool usable(SpectralIndexRaster r, int i) =>
        r.validPixels[i] != 0 &&
        r.values[i].isFinite &&
        r.values[i] >= -1 &&
        r.values[i] <= 1;

    final ndmiValues = <double>[];
    final ndviValues = <double>[];
    var land = 0;

    for (var i = 0; i < size; i++) {
      if (usable(ndwi, i) && ndwi.values[i] > 0) continue;
      land++;
      if (usable(ndmi, i)) ndmiValues.add(ndmi.values[i]);
      if (usable(ndvi, i)) ndviValues.add(ndvi.values[i]);
    }

    final validFraction = land == 0 ? 0.0 : ndmiValues.length / land;
    if (ndmiValues.isEmpty || validFraction < config.minValidFraction) {
      return unavailable('cobertura valida insuficiente.');
    }

    final current = _median(ndmiValues);
    final history = input.ndmiHistory
        .where((s) =>
            s.medianNdmi.isFinite &&
            s.medianNdmi.abs() <= 1 &&
            s.validFraction >= config.minValidFraction &&
            acquired.difference(s.acquiredAtUtc).inDays > 180 &&
            _seasonDistance(s.acquiredAtUtc, acquired) <=
                config.seasonWindowDays)
        .toList();

    if (history.length < config.minHistory) {
      return unavailable(
        'historial insuficiente (${history.length}/${config.minHistory}).',
      );
    }

    final dryness = drynessPercentile(
      current,
      history.map((s) => s.medianNdmi),
    );

    return FireSatelliteAnalysis(
      ndmiMedian: current,
      drynessPercentile: dryness,
      ndviMedian: ndviValues.isEmpty ? null : _median(ndviValues),
      validFraction: validFraction,
      explanations: [
        'Vegetacion mas seca que el ${(dryness! * 100).round()} % de las '
            'observaciones historicas de esta epoca.',
      ],
    );
  }

  static double? drynessPercentile(double current, Iterable<double> history) {
    var n = 0;
    var wetter = 0.0;
    for (final h in history) {
      n++;
      if (h > current) {
        wetter += 1;
      } else if (h == current) {
        wetter += 0.5;
      }
    }
    return n == 0 ? null : wetter / n;
  }

  double _median(List<double> values) {
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  int _seasonDistance(DateTime a, DateTime b) {
    int dayOfYear(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day)
            .difference(DateTime.utc(d.year))
            .inDays;
    final diff = (dayOfYear(a) - dayOfYear(b)).abs();
    return diff > 182 ? 365 - diff : diff;
  }
}