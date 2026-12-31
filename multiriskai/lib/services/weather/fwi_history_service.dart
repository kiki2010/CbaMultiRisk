/*
FWI History Service
  File location: lib/services/weather/fwi_history_service.dart

  30 / 12  /2026
Pide el historial de UNA estacion y arma fwiWeatherHistory.
*/
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../risk/fire/models/fire_risk_input.dart';
import 'fwi_history_builder.dart';

class FwiHistoryResult {
  final List<FireWeatherDailyRecord> records;
  final List<String> errors; // sin URLs ni claves

  const FwiHistoryResult(this.records, this.errors);
}

class FwiHistoryService {
  final String apiKey;
  final http.Client _client;

  FwiHistoryService({required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();

  Future<FwiHistoryResult> fetch({
    required String stationId,
    DateTime? nowUtc,
    int days = 30,
  }) async {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final items = <Map<String, dynamic>>[];
    final errors = <String>[];

    Future<bool> request(String path, [String? date]) async {
      try {
        final response = await _client
            .get(Uri.https('api.weather.com', path, {
              'stationId': stationId,
              'format': 'json',
              'units': 'm',
              'numericPrecision': 'decimal',
              if (date != null) 'date': date,
              'apiKey': apiKey,
            }))
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 204) return true;
        if (response.statusCode != 200) {
          errors.add('$path ${date ?? ''}: HTTP ${response.statusCode}');
          return false;
        }

        final decoded = jsonDecode(response.body);
        final list = decoded is Map ? decoded['observations'] : null;
        if (list is List) items.addAll(list.whereType<Map<String, dynamic>>());
        return true;
      } catch (e) {
        errors.add('$path ${date ?? ''}: ${e.runtimeType}');
        return false;
      }
    }

    var ok = await request('/v2/pws/observations/hourly/7day');

    var local = now;
    DateTime? newest;
    for (final item in items) {
      final utc = DateTime.tryParse('${item['obsTimeUtc']}');
      final stationTime = parseLocalTime(item['obsTimeLocal']);
      if (utc == null || stationTime == null) continue;
      if (newest == null || utc.isAfter(newest)) {
        newest = utc;
        local = now.add(stationTime.difference(utc));
      }
    }

    for (var back = 4; ok && back <= days; back++) {
      final d = DateTime.utc(local.year, local.month, local.day - back);
      final date = '${d.year}'
          '${d.month.toString().padLeft(2, '0')}'
          '${d.day.toString().padLeft(2, '0')}';
      ok = await request('/v2/pws/history/hourly', date);
    }

    // Sin lecturas repetidas
    final unique = {for (final i in items) i['obsTimeUtc']: i};

    return FwiHistoryResult(
      buildFwiHistory(unique.values, nowUtc: now),
      errors,
    );
  }
}