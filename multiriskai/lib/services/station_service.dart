import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/station_models.dart';

class StationException implements Exception {
  final String message;
  final String? technicalDetail;

  const StationException(this.message, [this.technicalDetail]);

  @override
  String toString() => message;
}

class StationService {
  static const String _host = 'api.weather.com';
  static const String _sourceLabel = 'Weather Underground PWS';
  static const Duration _timeout = Duration(seconds: 12);

  final String apiKey;
  final http.Client _client;

  StationService({
    required this.apiKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<List<NearbyStation>> fetchNearbyStations({
    required double userLat,
    required double userLon,
    required double radiusKm,
  }) async {
    if (apiKey.trim().isEmpty || apiKey == 'TU_API_KEY_AQUI') {
      throw const StationException(
        'Falta configurar la API key de Weather Underground.',
      );
    }

    if (!_isValidCoordinate(userLat, userLon)) {
      throw const StationException('Las coordenadas del usuario no son válidas.');
    }

    final uri = Uri.https(_host, '/v3/location/near', {
      'geocode': '${userLat.toStringAsFixed(6)},${userLon.toStringAsFixed(6)}',
      'product': 'pws',
      'format': 'json',
      'apiKey': apiKey,
    });

    final response = await _safeGet(uri);

    if (response.statusCode == 204) {
      debugPrint('[WU near] 204 No Content: sin estaciones cercanas.');
      return const [];
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StationException(
        'Weather Underground rechazó la API key (HTTP ${response.statusCode}). '
        'Verificá que la clave esté activa y asociada a una estación PWS.',
        response.body,
      );
    }

    if (response.statusCode != 200) {
      throw StationException(
        'Error al consultar estaciones cercanas (HTTP ${response.statusCode}).',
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

        if (id == null || id.isEmpty || !_isValidCoordinate(stationLat, stationLon)) {
          debugPrint('[WU near] Descartada índice $i (id=$id, lat=$stationLat, lon=$stationLon)');
          continue;
        }

        final distanceKm = _haversineKm(userLat, userLon, stationLat!, stationLon!);
        if (distanceKm > radiusKm) continue;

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
              observedAtUtc: epochSec != null
                  ? DateTime.fromMillisecondsSinceEpoch(epochSec * 1000, isUtc: true)
                  : null,
              fetchedAtUtc: nowUtc,
            ),
          ),
        );
      }

      nearby.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      return nearby;
    } on FormatException catch (e) {
      throw StationException(
        'La respuesta de Weather Underground tuvo un formato inesperado.',
        e.toString(),
      );
    }
  }

  Future<http.Response> _safeGet(Uri uri) async {
    try {
      return await _client.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const StationException(
        'Tiempo de espera agotado al conectar con Weather Underground.',
      );
    } on SocketException catch (e) {
      throw StationException(
        'Sin conexión a internet. Verificá tu red y volvé a intentar.',
        e.toString(),
      );
    } on http.ClientException catch (e) {
      throw StationException(
        'No se pudo completar la conexión con Weather Underground.',
        e.toString(),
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

  static bool _isValidCoordinate(double? lat, double? lon) {
    if (lat == null || lon == null) return false;
    if (!lat.isFinite || !lon.isFinite) return false;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
    if (lat == 0.0 && lon == 0.0) return false;
    return true;
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}