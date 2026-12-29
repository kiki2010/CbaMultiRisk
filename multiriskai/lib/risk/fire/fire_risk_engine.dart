/*
Fire Risk Engine
  File Location: lib/risk/fire/fire_risk_engine.dart
*/
import 'fire_risk_classifier.dart';
import 'fire_risk_model.dart';
import 'fire_satellite_analyzer.dart';
import 'fwi_calculator.dart';
import 'fwi_state.dart';
import 'models/fire_risk_input.dart';
import 'models/fire_risk_result.dart';

class FireRiskEngine {
  static const int recommendedHistoryDays = 30;

  static const int dcWarmupDays = 60;
  static const int maxGapDays = 3;
  static const double rainInvalidatesImageMm = 10;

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

  FireRiskResult? evaluate(FireRiskInput input, {FwiState? previousState}) {
    final history = _onePerDay(input);
    if (history.isEmpty) return null;

    final age = input.evaluatedAtUtc.difference(history.last.observedAtUtc);
    if (age > const Duration(hours: 48)) return null;

    var state = previousState;
    var days = <FireWeatherDailyRecord>[];
    if (state != null) {
      final from = state.day;
      days = history.where((r) => r.day.isAfter(from)).toList();
      if (days.isEmpty || !_isLinked(from, days)) state = null;
    }
    if (state == null) days = _latestChain(history);

    var codes = state?.codes ?? FwiMoistureCodes.standardStart;
    var beforeLast = codes;
    late FwiDailyResult daily;
    try {
      for (final day in days) {
        beforeLast = codes;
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

    final total = (state?.accumulatedDays ?? 0) + days.length;
    var missing = 0;
    var last = state?.day;
    for (final r in days) {
      if (last != null) missing += r.day.difference(last).inDays - 1;
      last = r.day;
    }

    final resume = FwiState(
      day: days.length > 1
          ? days[days.length - 2].day
          : state?.day ?? days.last.day.subtract(const Duration(days: 1)),
      codes: beforeLast,
      accumulatedDays: total - 1,
    );

    var satellite = analyzer.analyze(input);
    final imageWarnings = <String>[];
    final acquired = input.spectralAcquiredAtUtc;
    if (satellite.available && acquired != null) {
      final imageDay =
          DateTime.utc(acquired.year, acquired.month, acquired.day);
      final rain = history
          .where((r) => r.day.isAfter(imageDay))
          .fold(0.0, (sum, r) => sum + r.precipitation24hMm);
      if (rain >= rainInvalidatesImageMm) {
        imageWarnings.add(
          'Llovio ${rain.toStringAsFixed(1)} mm despues de la imagen '
          '(${acquired.day}/${acquired.month}): el satelite puede '
          'mostrar la vegetacion mas seca de lo que esta hoy.',
        );
      } else if (history.first.day.difference(imageDay).inDays > 1) {
        imageWarnings.add(
          'No hay datos para verificar toda la lluvia posterior a la imagen.',
        );
      }
    }

    final weather = model.weatherScore(daily.fwi);
    final score = model.combine(
      weatherScore: weather,
      dryness: satellite.drynessPercentile,
      validFraction: satellite.validFraction,
    );

    final coverage =
        (total / recommendedHistoryDays).clamp(0.0, 1.0).toDouble();
    final satelliteCoverage =
        satellite.available ? satellite.validFraction : 0.0;

    return FireRiskResult(
      level: classifier.classify(score),
      score: score,
      fwi: daily.fwi,
      resumeState: resume,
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
        if (total < dcWarmupDays)
          'FWI con $total dias acumulados: el DC aun depende del valor inicial.',
        if (missing > 0) 'Faltan $missing dias intermedios de clima.',
        ...satellite.warnings,
        ...imageWarnings,
      ],
      explanations: [
        'FWI ${daily.fwi.toStringAsFixed(1)}.',
        ...satellite.explanations,
      ],
    );
  }

  List<FireWeatherDailyRecord> _onePerDay(FireRiskInput input) {
    final sorted = input.fwiWeatherHistory
        .where((r) => !r.observedAtUtc.isAfter(input.evaluatedAtUtc))
        .toList()
      ..sort((a, b) => a.observedAtUtc.compareTo(b.observedAtUtc));
    final byDay = {for (final r in sorted) r.day: r};
    return byDay.values.toList()..sort((a, b) => a.day.compareTo(b.day));
  }

  bool _isLinked(DateTime from, List<FireWeatherDailyRecord> days) {
    var last = from;
    for (final r in days) {
      if (r.day.difference(last).inDays > maxGapDays) return false;
      last = r.day;
    }
    return true;
  }

  List<FireWeatherDailyRecord> _latestChain(
    List<FireWeatherDailyRecord> history,
  ) {
    var start = history.length - 1;
    while (start > 0 &&
        history[start].day.difference(history[start - 1].day).inDays <=
            maxGapDays) {
      start--;
    }
    return history.sublist(start);
  }
}