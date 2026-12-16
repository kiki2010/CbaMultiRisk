/*
Sentinel Hub
  File location: ../lib/services/sentinel_hub.dart
  Date: 16 / 12 / 2026
  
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

  static const String _evalscript = '''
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
  // Excluir píxeles sin datos, defectuosos,
  // sombras de nubes, nubes y nieve.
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

  Future<NdviRaster> getNdvi({
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to,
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
      'evalscript': _evalscript,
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
        'Error al obtener NDVI: '
        '${response.statusCode} - '
        '${utf8.decode(response.bodyBytes, allowMalformed: true)}',
      );
    }

    return _decoder.decode(
      bytes: response.bodyBytes,
      bounds: bounds,
    );
  }

  void dispose() {
    _client.close();
  }
}
