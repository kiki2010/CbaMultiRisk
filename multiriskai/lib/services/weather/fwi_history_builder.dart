/*
FWI History Builder
  File location: lib/services/weather/fwi_history_builder.dart

Convierte lecturas historicas de Weather Underground (units=m)
en un registro de mediodia por dia, con lluvia de 24 h.
*/
import '../../risk/fire/models/fire_risk_input.dart';

class _Reading {
  final DateTime utc;
  final DateTime local;
  final double? temp, humidity, windKmh, rainTotal;

  _Reading(this.utc, this.local, this.temp, this.humidity, this.windKmh,
      this.rainTotal);

  int get minutesFromNoon => (local.hour * 60 + local.minute - 720).abs();
}

DateTime? parseLocalTime(dynamic raw) =>
    raw is String ? DateTime.tryParse('${raw.trim()}Z') : null;

List<FireWeatherDailyRecord> buildFwiHistory(
  Iterable<Map<String, dynamic>> items, {
  required DateTime nowUtc,
  Duration noonTolerance = const Duration(hours: 1),
}) {
  double? number(dynamic v, double min, double max) =>
      v is num && v >= min && v <= max ? v.toDouble() : null;

  final days = <DateTime, List<_Reading>>{};

  for (final item in items) {
    final raw = item['obsTimeUtc'];
    final utc = raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
    final metric = item['metric'];
    final local = parseLocalTime(item['obsTimeLocal']);
    if (local == null) continue;
    if (utc == null || utc.isAfter(nowUtc) || item['qcStatus'] == 0) continue;
    if (metric is! Map) continue;

    final day = DateTime.utc(local.year, local.month, local.day);

    days.putIfAbsent(day, () => []).add(_Reading(
          utc,
          local,
          number(metric['tempAvg'], -90, 65),
          number(item['humidityAvg'], 0, 100),
          number(metric['windspeedAvg'], 0, 360),
          number(metric['precipTotal'], 0, 2000),
        ));
  }

  _Reading? noon(List<_Reading> readings, bool Function(_Reading) usable) {
    _Reading? best;
    for (final r in readings) {
      if (!usable(r) || r.minutesFromNoon > noonTolerance.inMinutes) continue;
      if (best == null || r.minutesFromNoon < best.minutesFromNoon) best = r;
    }
    return best;
  }

  final result = <FireWeatherDailyRecord>[];

  for (final day in days.keys.toList()..sort()) {
    final sample = days[day]!.last;
    final offset = sample.local.difference(sample.utc);
    final noonUtc = day.add(const Duration(hours: 12)).subtract(offset);
    if (nowUtc.isBefore(noonUtc)) continue;

    final previous = days[day.subtract(const Duration(days: 1))];
    if (previous == null) continue;

    final today = noon(
      days[day]!,
      (r) =>
          r.temp != null &&
          r.humidity != null &&
          r.windKmh != null &&
          r.rainTotal != null,
    );
    final yesterdayNoon = noon(previous, (r) => r.rainTotal != null);

    _Reading? yesterdayEnd;
    for (final r in previous) {
      if (r.rainTotal == null || r.local.hour * 60 + r.local.minute < 1350) {
        continue;
      }
      if (yesterdayEnd == null || r.utc.isAfter(yesterdayEnd.utc)) {
        yesterdayEnd = r;
      }
    }

    if (today == null || yesterdayNoon == null || yesterdayEnd == null) {
      continue;
    }

    final afterNoon = yesterdayEnd.rainTotal! - yesterdayNoon.rainTotal!;
    if (afterNoon < -0.01) continue;

    result.add(FireWeatherDailyRecord(
      observedAtUtc: today.utc,
      localDate: day,
      temperatureCelsius: today.temp!,
      relativeHumidityPercent: today.humidity!,
      windSpeedKmh: today.windKmh!,
      precipitation24hMm: (afterNoon < 0 ? 0 : afterNoon) + today.rainTotal!,
    ));
  }

  return result;
}