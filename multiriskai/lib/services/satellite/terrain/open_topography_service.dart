/*
open topography
  file location: lib\services\open_topography_service.dart

  21 / 12 / 2026

  MADE BY KIKI :P
*/

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../config/api_config.dart';
import '../../../models/geo/geo_models.dart';
import '../../shared/secret_redactor.dart';

enum TerrainDataSet {
  anadem('ANADEM'),
  gedtm30('GEDTM30');

  const TerrainDataSet(this.demType);
  final String demType;
}

class TerrainDownload {
  final Uint8List bytes;
  final TerrainDataSet dataSet;
  final GeoBound requestedBounds;
  final DateTime fetchedAtUtc;

  const TerrainDownload({
    required this.bytes,
    required this.dataSet,
    required this.requestedBounds,
    required this.fetchedAtUtc
  });
}

class OpenTopographyException implements Exception {
  final String message;
  const OpenTopographyException(this.message);

  @override
  String toString() => message;
}

class OpenTopographyService {
  static const Duration _timeout = Duration(seconds: 60);

  final http.Client _client;

  OpenTopographyService({http.Client? client})
    : _client = client ?? http.Client();

  Future<TerrainDownload> fetchDem({
    required GeoBound bounds,
    TerrainDataSet dataSet = TerrainDataSet.anadem,
  }) async {
    if (!ApiConfig.hasOpenTopographyApiKey) {
      throw const OpenTopographyException(
        'Falta OPENTOPOGRAPHY_API_KEY en .env'
      );
    }

    if  (bounds.south >= bounds.north || bounds.west >= bounds.east) {
      throw const OpenTopographyException('Los límites pedidos no son válidos.');
    }

    final uri = Uri.https('portal.opentopography.org', '/API/globaldem', {
      'demtype': dataSet.demType,
      'south': '${bounds.south}',
      'north': '${bounds.north}',
      'west' : '${bounds.west}' ,
      'east' : '${bounds.east}' ,
      'outputFormat': 'GTiff',
      'API_Key': ApiConfig.openTopographyApiKey,
    });
    
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const OpenTopographyException('OpenTopography tardó demasiado.');
    } catch (e) {
      throw OpenTopographyException(
        'Error de conexion: ${redactSecrets(e.toString())}'
      );
    }

    if (response.statusCode != 200) {
      final body = redactSecrets(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      ).replaceAll(ApiConfig.openTopographyApiKey, '***');

      throw OpenTopographyException(
        'OpenTopography respondió HTTP ${response.statusCode}: $body',
      );
    }

    if (!_isTiff(response.bodyBytes)) {
      throw const OpenTopographyException('La respuesta no es un GeoTIFF.');
    }

    return TerrainDownload(bytes: response.bodyBytes, dataSet: dataSet, requestedBounds: bounds, fetchedAtUtc: DateTime.now().toUtc());
  }

  static bool _isTiff(Uint8List b) =>
    b.length > 8 &&
    ((b[0] == 0x49 && b[1] == 0x49) || (b[0] == 0x4D && b[1] == 0x4D));

  void dispose() => _client.close();
}