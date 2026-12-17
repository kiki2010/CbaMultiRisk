
/*
Sentinel Hub
  File location: ../lib/services/sentinel_hub.dart
  Date: 17 / 12 / 2026

  Comment: added NDWI

  Made by 'Kiki' 😝
*/

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/sentinel_hub_config.dart';
import '../models/geo_models.dart';
import '../models/ndvi_models.dart';
import 'geotiff_decoder.dart';
import 'sentinel_hub_auth.dart';

class SentinelHubService {
  final http.Client _client;

  final String clientId;
  final String clientSecret;

  late final SentinelHubAuth _auth;

  final GeoTiffDecoder _decoder = GeoTiffDecoder();

  SentinelHubService({
    required this.clientId,
    required this.clientSecret,
    http.Client? client,
  }) : _client = client ?? http.Client() {
    _auth = SentinelHubAuth(client: _client);
  }

  // NDVI: estado de la vegetación.
  static const String _ndviEvalscript = '''
  //VERSION=3

  function setup() {
    return {
      input: ["B04", "B08", "SCL", "dataMask"],
      output: {
        bands: 1,
        sampleType: "FLOAT32"
      }
    };
  }

  function evaluatePixel(sample) {
    if (
      sample.dataMask === 0 ||
      sample.SCL === 0 ||
      sample.SCL === 1 ||
      sample.SCL === 3 ||
      sample.SCL === 8 ||
      sample.SCL === 9 ||
      sample.SCL === 10 ||
      sample.SCL === 11
    ) {
      return [NaN];
    }

    var denominator = sample.B08 + sample.B04;

    if (denominator === 0) {
      return [NaN];
    }

    var ndvi = (sample.B08 - sample.B04) / denominator;

    return [ndvi];
  }
  ''';

  // NDMI: humedad de la vegetación.
  static const String _ndmiEvalscript = '''
  //VERSION=3

  function setup() {
    return {
      input: ["B08", "B11", "SCL", "dataMask"],
      output: {
        bands: 1,
        sampleType: "FLOAT32"
      }
    };
  }

  function evaluatePixel(sample) {
    if (
      sample.dataMask === 0 ||
      sample.SCL === 0 ||
      sample.SCL === 1 ||
      sample.SCL === 3 ||
      sample.SCL === 8 ||
      sample.SCL === 9 ||
      sample.SCL === 10 ||
      sample.SCL === 11
    ) {
      return [NaN];
    }

    var denominator = sample.B08 + sample.B11;

    if (denominator === 0) {
      return [NaN];
    }

    var ndmi = (sample.B08 - sample.B11) / denominator;

    return [ndmi];
  }
  ''';

  // NDWI --> Detección de superficie de AGUA
  static const String _ndwiEvalscript = '''
  //VERSION=3

  function setup() {
    return {
      input: ["B03", "B08", "SCL", "dataMask"],
      output: {
        bands: 1,
        sampleType: "FLOAT32"
      }
    };
  }

  function evaluatePixel(sample) {
    if (
      sample.dataMask === 0 ||
      sample.SCL === 0 ||
      sample.SCL === 1 ||
      sample.SCL === 3 ||
      sample.SCL === 8 ||
      sample.SCL === 9 ||
      sample.SCL === 10 ||
      sample.SCL === 11
    ) {
      return [NaN];
    }

    var denominator = sample.B03 + sample.B08;

    if (denominator === 0) {
      return [NaN];
    }

    var ndwi = (sample.B03 - sample.B08) / denominator;

    return [ndwi];
  }
  '''
  ;

  Future<SpectralIndexRaster> getNdvi({
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to,
  }) async {
    return _getIndex(
      indexType: SpectralIndexType.ndvi,
      aoi: aoi,
      from: from,
      to: to,
      evalscript: _ndviEvalscript,
      indexName: 'NDVI',
    );
  }

  Future<SpectralIndexRaster> getNdmi({
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to,
  }) async {
    return _getIndex(
      indexType: SpectralIndexType.ndmi,
      aoi: aoi,
      from: from,
      to: to,
      evalscript: _ndmiEvalscript,
      indexName: 'NDMI',
    );
  }

  Future<SpectralIndexRaster> getNdwi({
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to,
  }) async {
    return _getIndex(
      indexType: SpectralIndexType.ndwi,
      aoi: aoi,
      from: from,
      to: to,
      evalscript: _ndwiEvalscript,
      indexName: 'NDWI',
    );
  }

  Future<SpectralIndexRaster> _getIndex({
    required SpectralIndexType indexType,
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to,
    required String evalscript,
    required String indexName,
  }) async {
    if (from.isAfter(to)) {
      throw ArgumentError(
        'La fecha inicial no puede ser posterior a la fecha final.',
      );
    }

    final accessToken = await _auth.getAccessToken(
      clientId: clientId,
      clientSecret: clientSecret,
    );

    final bounds = aoi.bounds;

    final requestBody = {
      'input': {
        'bounds': {
          'bbox': bounds.toList(),
          'properties': {
            'crs': 'http://www.opengis.net/def/crs/OGC/1.3/CRS84',
          },
        },
        'data': [
          {
            'type': 'S2L2A',
            'dataFilter': {
              'timeRange': {
                'from': from.toUtc().toIso8601String(),
                'to': to.toUtc().toIso8601String(),
              },
              'mosaickingOrder': 'leastCC',
            },
          },
        ],
      },
      'output': {
        'width': 256,
        'height': 256,
        'responses': [
          {
            'identifier': 'default',
            'format': {
              'type': 'image/tiff',
            },
          },
        ],
      },
      'evalscript': evalscript,
    };

    final response = await _client.post(
      SentinelHubConfig.processUri,
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json',
        'Accept': 'image/tiff',
      },
      body: jsonEncode(requestBody),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Error al obtener $indexName: '
        '${response.statusCode} - '
        '${utf8.decode(response.bodyBytes, allowMalformed: true)}',
      );
    }

    return _decoder.decode(
      bytes: response.bodyBytes,
      bounds: bounds,
      indexType: indexType,
    );
  }

  void dispose() {
    _client.close();
  }
}