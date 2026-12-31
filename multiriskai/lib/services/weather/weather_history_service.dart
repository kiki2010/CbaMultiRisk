/*
Weather History Service
  31 / 12 / 2026

MADE BY KIKI LOCO
*/

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../risk/fire/models/fire_risk_input.dart';
import 'fwi_history_service.dart';
import 'open_meteo_history.dart';

class WeatherHistoryService {
  WeatherHistoryService({
    required this.apiKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;

  String? _cachedKey;
  Future<List<FireWeatherDailyRecord>>? _cachedFuture;

  Future<List<FireWeatherDailyRecord>> fetchDailyHistory({
    required double latitude,
    required double longitude,
    String? stationId
  }) {
    final now = DateTime.now();
    final key = '${latitude.toStringAsFixed(2)},' '${longitude.toStringAsFixed(2)},' '${stationId ?? ''},' '${now.day}-${now.hour}';

    if (key != _cachedKey || _cachedFuture == null) {
      _cachedKey = key;
      _cachedFuture = _load(
        latitude: latitude,
        longitude: longitude,
        stationId: stationId,
      ).then((records) {
        if (records.isEmpty && _cachedKey == key) {
          _cachedKey = null;
          _cachedFuture = null;
        }
        return records;
      }, onError: (Object error, StackTrace stackTrace) {
        if (_cachedKey == key) {
          _cachedKey = null;
          _cachedFuture = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      });
    }

    return _cachedFuture!;
  }

  Future<List<FireWeatherDailyRecord>> _load({
    required double latitude,
    required double longitude,
    String? stationId,
  }) async {
    final byDay = <DateTime, FireWeatherDailyRecord>{};

    try {
      final global = await fetchOpenMeteoHistory(_client, latitude, longitude);
      for (final r in global) {
        byDay[r.day] = r;
      }
    } catch (e) {
      debugPrint('[FWI] Open-Meteo: ${e.runtimeType}');
    }

    if (stationId != null && stationId.isNotEmpty) {
      final history = await FwiHistoryService(
        apiKey: apiKey,
        client: _client,
      ).fetch(stationId: stationId);
      for (final r in history.records) {
        byDay[r.day] = r;
      }
      debugPrint('[FWI] días de estación: ${history.records.length}');
    }

    debugPrint('[FWI] días totales: ${byDay.length}');
    return byDay.values.toList();
  }

  void dispose() => _client.close();
}