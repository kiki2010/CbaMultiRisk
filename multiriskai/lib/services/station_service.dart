/*
Get Stations Data + In-Memory Cache + Freshest Selector (I❤️PWS)
  File location: ../lib/services/station_service.dart
  Date: 22 / 12 / 2026
  Comments: Cache Added
  Made by 'Kiki' 
  #1 Weather Stations Fan
*/

// LIBRARIES []~(￣▽￣)~*

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

// MODELS AND SERVICES o((>ω< ))o
import '../models/station_models.dart';
import '../models/weather_observation.dart';
import 'geo_utils.dart';
import 'secret_redactor.dart';

class StationException implements Exception {
  final String message;
  final String? technicalDetail;

  const StationException(this.message, [this.technicalDetail]);

  @override
  String toString() => message;
}

class _CacheEntry<T> {
  final T value;
  final DateTime storedAtUtc;
  
  const _CacheEntry({
    required this.value,
    required this.storedAtUtc,
  });

  bool isFresh(Duration ttl) => DateTime.now().toUtc().difference(storedAtUtc) < ttl;
}

class StationService {
  static const String _host = 'api.weather.com';
  static const String _sourceLabel = 'Weather Underground PWS';
  static const Duration _timeout = Duration(seconds: 12);

  static const Duration nearbyStationTtl = Duration(hours: 6);
  static const Duration observationsTtl  = Duration(minutes: 10);
  static const Duration defaultMaxStationAge = Duration(minutes: 30);

  final String apiKey;
  final http.Client _client;

  final Map<String, _CacheEntry<List<NearbyStation>>> _nearbyCache = {};
  final Map<String, _CacheEntry<WeatherObservations?>> _observationsCache = {};

  StationService({
    required this.apiKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<List<NearbyStation>> fetchNearbyStations({
    required double userLat,
    required double userLon,
    double? radiusKm,
    bool forceRefresh = false,
  }) async {
    if (apiKey.trim().isEmpty || apiKey == '') {
      throw const StationException(
        'The Weather Underground API key still needs to be configured.',
      );
    }

    if (!GeoUtils.isValidCoordinate(userLat, userLon)) {
      throw const StationException(
        'The users coordinates are not valid.'
      );
    }

    final cacheKey = '${userLat.toStringAsFixed(2)},${userLon.toStringAsFixed(2)}';

    final cached = _nearbyCache[cacheKey];

    if (!forceRefresh && cached != null && cached.isFresh(nearbyStationTtl)) {
      debugPrint('[WU near] Using stations from cache ($cacheKey)');
      return _filterByRadius(cached.value, radiusKm);
    }

    final uri = Uri.https(_host, '/v3/location/near', {
      'geocode': '${userLat.toStringAsFixed(6)},${userLon.toStringAsFixed(6)}',
      'product': 'pws',
      'format': 'json',
      'apiKey': apiKey,
    });

    final response = await _safeGet(uri);

    if (response.statusCode == 204) {
      debugPrint('[WU near] 204 No Content: no nearby stations');
      _nearbyCache[cacheKey] = _CacheEntry(
        value: const [],
        storedAtUtc: DateTime.now().toUtc(),
      );
      return const [];
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StationException(
        'Weather Underground rejected the API key (HTTP ${response.statusCode}). '
        'Verify that the key is active and associated with a PWS station.',
        response.body,
      );
    }

    if (response.statusCode != 200) {
      throw StationException(
        'Error retrieving nearby stations (HTTP ${response.statusCode}).',
        response.body,
      );
    }

    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final location = decoded['location'] as Map<String, dynamic>?;
      if (location == null) return const [];

      final ids = location['stationId'] as List<dynamic>? ?? const [];
      final names = location['stationName'] as List<dynamic>? ?? const [];
      final lats = location['latitude'] as List<dynamic>? ?? const [];
      final lons = location['longitude'] as List<dynamic>? ?? const [];
      final qcList = location['qcStatus'] as List<dynamic>? ?? const [];
      final updateTimes = location['updateTimeUtc'] as List<dynamic>? ?? const [];

      final nowUtc = DateTime.now().toUtc();
      final nearby = <NearbyStation>[];

      for (var i = 0; i < ids.length; i++) {
        final id = _listItem(ids, i)?.toString().trim();
        final stationLat = _toDouble(_listItem(lats, i));
        final stationLon = _toDouble(_listItem(lons, i));

        if (id == null || id.isEmpty || !GeoUtils.isValidCoordinate(stationLat, stationLon)) {
          debugPrint('[WU near] Index excluded $i (id=$id, lat=$stationLat, lon=$stationLon)');
          continue;
        }

        final distanceKm = GeoUtils.haversineKm(userLat, userLon, stationLat!, stationLon!);
        final rawName = _listItem(names, i)?.toString().trim();
        final epochSec = _toInt(_listItem(updateTimes, i));

        nearby.add(
          NearbyStation(
            distanceKm: distanceKm,
            station: WeatherStation(
              id: id,
              name: (rawName != null && rawName.isNotEmpty) ? rawName : id,
              latitude: stationLat,
              longitude: stationLon,
              source: _sourceLabel,
              qcStatus: _toInt(_listItem(qcList, i)),
              lastUpdateUtc: epochSec != null
                  ? DateTime.fromMillisecondsSinceEpoch(epochSec * 1000, isUtc: true)
                  : null,
              fetchedAtUtc: nowUtc,
            ),
          ),
        );
      }

      nearby.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      final unmodifiable = List<NearbyStation>.unmodifiable(nearby);
        _nearbyCache[cacheKey] = _CacheEntry(value: unmodifiable, storedAtUtc: nowUtc);
      
      return _filterByRadius(unmodifiable, radiusKm);
    } on FormatException catch (e) {
      throw StationException(
        'The response from Weather Underground came in an unexpected format.',
        e.toString(),
      );
    }
  }

  Future<WeatherObservations?> fetchCurrentObservations({
    required NearbyStation station,
    bool forceRefresh = false,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const StationException('The Weather Underground API key still needs to be configured.');
    }

    final stationId = station.station.id;
    final cached = _observationsCache[stationId];

    if (!forceRefresh && cached != null && cached.isFresh(observationsTtl)) {
      debugPrint('[Weather] Using observation from cache ($stationId).');
      return cached.value;
    }

    final uri = Uri.https(
      _host,
      '/v2/pws/observations/current',
      {
        'stationId': station.station.id,
        'format': 'json',
        'units': 'm',
        'numericPrecision': 'decimal',
        'apiKey': apiKey,
      },
    );

    final response = await _safeGet(uri);

    if (response.statusCode == 204 || response.statusCode == 404) {
      _observationsCache[stationId] = _CacheEntry(
        value: null,
        storedAtUtc: DateTime.now().toUtc(),
      );
      return null;
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StationException(
        'Weather Underground rejected the API key.',
        response.body,
      );
    }

    if (response.statusCode != 200) {
      throw StationException(
        'Error retrieving observations (HTTP ${response.statusCode}).',
        response.body,
      );
    }

    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;

      final observations =
        decoded['observations'] as List<dynamic>? ?? const [];

      if (observations.isEmpty) return null;

      final item = observations.first as Map<String, dynamic>;

      final rawTime = item['obsTimeUtc'];

      if (rawTime is! String || rawTime.trim().isEmpty) {
        return null;
      }

      final observedAt = DateTime.tryParse(rawTime)?.toUtc();
      if (observedAt == null) return null;

      final metric = item['metric'] as Map<String, dynamic>? ?? {};

      final windSpeed = _toDouble(metric['windSpeed']);
      final windGust = _toDouble(metric['windGust']);

      final result = WeatherObservations(
        provider: WeatherProvider.weatherUnderground,
        observedAtUtc: observedAt,
        latitude: _toDouble(item['lat']) ?? station.station.latitude,
        longitude: _toDouble(item['lon']) ?? station.station.longitude,
        temperatureCelsius: _toDouble(metric['temp']),
        humidityPercent: _toDouble(item['humidity']),
        windSpeedMetersPerSecond: windSpeed == null ? null : windSpeed / 3.6,
        windDirectionDegrees: _toDouble(item['winddir']),
        windGustMetersPerSecond: windGust == null ? null : windGust / 3.6,
        precipitationRateMmPerHour: _toDouble(metric['precipRate']),
        precipitationTotalMm: _toDouble(metric['precipTotal']),
        pressureHpa: _toDouble(metric['pressure']),
      );

      _observationsCache[stationId] = _CacheEntry(value: result, storedAtUtc: DateTime.now().toUtc());

      return result;

    } on FormatException catch (e) {
      throw StationException(
        'The response to the observations had an unexpected format.',
        e.toString(),
      );
    } on TypeError catch (e) {
      throw StationException(
        'The meteorological data could not be interpreted.',
        e.toString(),
      );
    }
  }

  NearbyStation? selectFreshest({
    required List<NearbyStation> stations,
    Duration maxAge = defaultMaxStationAge,
  }) {
    if (stations.isEmpty) return null;

    final nowUtc = DateTime.now().toUtc();
    final recent = stations.where((s) {
      final updated = s.station.lastUpdateUtc;
      if (updated == null) return false;
      return nowUtc.difference(updated) <= maxAge;
    }).toList();

    if (recent.isEmpty) return null;

    recent.sort((a, b) {
      final byTime = b.station.lastUpdateUtc!.compareTo(
        a.station.lastUpdateUtc!,
      );
      return byTime != 0 ? byTime : a.distanceKm.compareTo(b.distanceKm);
    });

    return recent.first;
  }

  void clearCache() {
    _nearbyCache.clear();
    _observationsCache.clear();
  }

  void dispose() {
    _client.close();
  }

  List<NearbyStation> _filterByRadius(
    List<NearbyStation> stations,
    double? radiusKm,
  ) {
    if (radiusKm == null) return stations;
    return stations.where((s) => s.distanceKm <= radiusKm).toList();
  }

  Future<http.Response> _safeGet(Uri uri) async {
    try {
      return await _client.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const StationException(
        'Connection to Weather Underground timed out.',
      );
    } on SocketException catch (e) {
      throw StationException(
        'No internet connection. Check your network and try again.',
        redactSecrets(e.toString()),
      );
    } on http.ClientException catch (e) {
      throw StationException(
        'The connection to Weather Underground could not be completed.',
        redactSecrets(e.toString()),
      );
    }
  }

  static dynamic _listItem(List<dynamic> list, int index) {
    return index < list.length ? list[index] : null;
  }

  static double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}