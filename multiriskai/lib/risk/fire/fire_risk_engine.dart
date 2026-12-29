/*
Fire Risk Engine
  File Location: lib/risk/fire/fire_risk_engine.dart
*/
import 'fire_risk_classifier.dart';
import 'fire_risk_model.dart';
import 'fire_satellite_analyzer.dart';
import 'fwi_calculator.dart';
import 'models/fire_risk_input.dart';
import 'models/fire_risk_result.dart';

class FireRiskEngine {
  static const int recommendedHistoryDays = 30;

  final FwiCalculator calculator;
  final FireSatelliteAnalyzer analyzer;
  final FireRiskModel model;
  final FireRiskClassifier classifier;

  FireRiskEngine({
    FwiCalculator? calculator,
    this.analyzer = const FireSatelliteAnalyzer(),
    this.model = const FireRiskModel(),
    this.classifier = const FireRiskClassifier(),
  }) : calculator = calculator ?? FwiCalculator();

  FireRiskResult? evaluate(
    FireRiskInput input, {
    FwiMoistureCodes initialCodes = FwiMoistureCodes.standardStart,
  }) {
    final days = _latestConsecutiveDays(input);
    if (days.isEmpty) return null;

    var codes = initialCodes;
    late FwiDailyResult daily;
    try {
      for (final day in days) {
        daily = calculator.calculateDaily(
          weather: day,
          previous: codes,
          latitude: input.latitude,
        );
        codes = daily.moistureCodes;
      }
    } on ArgumentError {
      return null;
    }

    final satellite = analyzer.analyze(input);
    final weather = model.weatherScore(daily.fwi);
    final score = model.combine(
      weatherScore: weather,
      dryness: satellite.drynessPercentile,
      validFraction: satellite.validFraction,
    );

    final coverage =
        (days.length / recommendedHistoryDays).clamp(0.0, 1.0).toDouble();
    final satelliteCoverage =
        satellite.available ? satellite.validFraction : 0.0;

    return FireRiskResult(
      level: classifier.classify(score),
      score: score,
      fwi: daily.fwi,
      confidence: (coverage + satelliteCoverage) / 2,
      evaluatedAtUtc: input.evaluatedAtUtc,
      components: [
        FireRiskComponent(
          name: 'FWI',
          value: daily.fwi,
          normalizedValue: weather,
          weight: 1,
          available: true,
        ),
        FireRiskComponent(
          name: 'Sequedad NDMI',
          value: satellite.ndmiMedian,
          normalizedValue: satellite.drynessPercentile,
          weight: satellite.available
              ? model.alpha * satellite.validFraction
              : 0,
          available: satellite.available,
        ),
      ],
      warnings: [
        if (days.length < recommendedHistoryDays)
          'FWI calculado con ${days.length} dias de historial.',
        ...satellite.warnings,
      ],
      explanations: [
        'FWI ${daily.fwi.toStringAsFixed(1)}.',
        ...satellite.explanations,
      ],
    );
  }

  List<FireWeatherDailyRecord> _latestConsecutiveDays(FireRiskInput input) {
    final sorted = input.fwiWeatherHistory
        .where((r) => !r.observedAtUtc.isAfter(input.evaluatedAtUtc))
        .toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    if (sorted.isEmpty) return const [];

    final age = input.evaluatedAtUtc.difference(sorted.last.observedAtUtc);
    if (age > const Duration(hours: 48)) return const [];

    final result = [sorted.last];
    for (var i = sorted.length - 2; i >= 0; i--) {
      final gap = result.last.day.difference(sorted[i].day).inDays;
      if (gap == 0) continue;
      if (gap != 1) break;
      result.add(sorted[i]);
    }
    return result.reversed.toList();
  }
}