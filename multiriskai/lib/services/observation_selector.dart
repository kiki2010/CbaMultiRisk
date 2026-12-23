/*
Closest Station Observation Selector
  File location: ../lib/services/observation_selector.dart
  23 / 12 / 2026
*/
import '../models/station_models.dart';
import '../models/weather_observation.dart';

enum ObservationFreshness { recent, delayed, stale, unavailable }

/// Labels only: they never reject an observation.
ObservationFreshness classifyAge(Duration? age) {
  if (age == null) return ObservationFreshness.unavailable;
  if (age <= const Duration(minutes: 30)) return ObservationFreshness.recent;
  if (age <= const Duration(hours: 3)) return ObservationFreshness.delayed;
  return ObservationFreshness.stale;
}

class StationObservationResult {
  final NearbyStation? station;
  final WeatherObservations? observation;
  final Duration? age;
  final bool usedFallback;
  final List<String> errors;

  const StationObservationResult({
    this.station,
    this.observation,
    this.age,
    this.usedFallback = false,
    this.errors = const [],
  });

  ObservationFreshness get freshness => classifyAge(age);
}

Future<StationObservationResult> selectClosestObservation({
  required List<NearbyStation> stations,
  required Future<WeatherObservations?> Function(NearbyStation) fetch,
  DateTime? nowUtc,
}) async {
  final sorted = [...stations]
    ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  final candidates = sorted.take(2).toList();
  final errors = <String>[];

  for (var i = 0; i < candidates.length; i++) {
    try {
      final observation = await fetch(candidates[i]);
      if (observation == null) continue;

      final now = (nowUtc ?? DateTime.now()).toUtc();
      final age = now.difference(observation.observedAtUtc);

      return StationObservationResult(
        station: candidates[i],
        observation: observation,
        age: age.isNegative ? Duration.zero : age,
        usedFallback: i > 0,
        errors: errors,
      );
    } on Exception catch (e) {
      errors.add('${candidates[i].station.id}: $e');
    }
  }

  return StationObservationResult(errors: errors);
}