/*
NDMI History (esto sirve para el calculo de riesgo de incendio)
  29 / 12 / 2026

  MADE BY KIKI :P
*/

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../config/api_config.dart';
import '../../../models/geo/geo_models.dart';
import '../../../risk/fire/models/fire_risk_input.dart';
import 'sentinel_hub.dart';

final _ndmiRequests = <String, Future<List<NdmiHistorySample>>>{};

extension NdmiHistory on SentinelHubService {
  // NDMI de la misma época en los 5 años anteriores (Statistical API)
  Future<List<NdmiHistorySample>> fetchNdmiHistory(
      GeoBound bounds, DateTime acquired) {
    final key = 'ndmi2_${bounds.toList().map((v) => v.toStringAsFixed(3)).join('_')}'
        '_${acquired.year}_${acquired.month}_${acquired.day}';
    return _ndmiRequests[key] ??= _loadNdmi(key, bounds, acquired)
      ..catchError((Object _) {
        _ndmiRequests.remove(key);
        return <NdmiHistorySample>[];
      });
  }

  Future<List<NdmiHistorySample>> _loadNdmi(
      String key, GeoBound bounds, DateTime acquired) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/$key.json');
    List<dynamic> rows;

    if (await file.exists()) {
      rows = jsonDecode(await file.readAsString()) as List;
    } else {
      rows = [];
      const script = '''
//VERSION=3
function setup() {
  return {
    input: ["B03", "B08", "B11", "SCL", "dataMask"],
    output: [
      {id: "ndmi", bands: 1, sampleType: "FLOAT32"},
      {id: "valid", bands: 1, sampleType: "FLOAT32"},
      {id: "dataMask", bands: 1}
    ]
  };
}
function evaluatePixel(s) {
  var clear = [0, 1, 3, 8, 9, 10, 11].indexOf(s.SCL) < 0 &&
      s.B08 + s.B11 > 0 && s.B03 + s.B08 > 0;
  var water = clear && (s.B03 - s.B08) / (s.B03 + s.B08) > 0;
  return {
    ndmi: [clear ? (s.B08 - s.B11) / (s.B08 + s.B11) : NaN],
    valid: [clear ? 1 : 0],
    dataMask: [s.dataMask === 1 && !water ? 1 : 0]
  };
}
''';
      final uri = ApiConfig.sentinelProcessUri.replace(
          path: ApiConfig.sentinelProcessUri.path
              .replaceAll('process', 'statistics'));
      print('[NDMI] pidiendo a $uri');

      final client = http.Client();
      final token = await _token(client);

      for (var back = 1; back <= 5; back++) {
        final center = DateTime.utc(
            acquired.year - back, acquired.month, acquired.day);
        final response = await client
            .post(uri,
                headers: {
                  'Authorization': 'Bearer $token',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({
                  'input': {
                    'bounds': {
                      'bbox': bounds.toList(),
                      'properties': {
                        'crs': 'http://www.opengis.net/def/crs/OGC/1.3/CRS84'
                      },
                    },
                    'data': [
                      {'type': 'sentinel-2-l2a'}
                    ],
                  },
                  'aggregation': {
                    'timeRange': {
                      'from': center
                          .subtract(const Duration(days: 30))
                          .toIso8601String(),
                      'to': center
                          .add(const Duration(days: 30))
                          .toIso8601String(),
                    },
                    'aggregationInterval': {'of': 'P1D'},
                    'width': 128,
                    'height': 128,
                    'evalscript': script,
                  },
                  'calculations': {
                    'default': {
                      'statistics': {
                        'default': {
                          'percentiles': {'k': [50]}
                        }
                      }
                    }
                  },
                }))
            .timeout(const Duration(seconds: 45));
        if (response.statusCode != 200) {
          throw Exception(
              'Statistics HTTP ${response.statusCode}: ${response.body}');
        }
        final data = jsonDecode(response.body)['data'] as List;
        print('[NDMI] ${center.year}: ${data.length} fechas');
        if (data.isNotEmpty && rows.isEmpty) {
          print('[NDMI] ejemplo: ${jsonEncode(data.first)}');
        }
        for (final item in data) {
          final median = item['outputs']?['ndmi']?['bands']?['B0']?['stats']
              ?['percentiles']?['50.0'];
          final valid =
              item['outputs']?['valid']?['bands']?['B0']?['stats']?['mean'];
          if (median is num && valid is num) {
            rows.add([item['interval']['from'], median, valid]);
          }
        }
      }
      client.close();
      print('[NDMI] muestras utiles: ${rows.length}');
      // no guardar un resultado vacio
      if (rows.isNotEmpty) await file.writeAsString(jsonEncode(rows));
    }

    return [
      for (final r in rows)
        NdmiHistorySample(
          acquiredAtUtc: DateTime.parse(r[0] as String),
          medianNdmi: (r[1] as num).toDouble(),
          validFraction: (r[2] as num).toDouble(),
        )
    ];
  }

  Future<String> _token(http.Client client) async {
    final credentials = base64Encode(utf8.encode('$clientId:$clientSecret'));
    final response = await client.post(
      ApiConfig.sentinelTokenUri,
      headers: {
        'Authorization': 'Basic $credentials',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: const {'grant_type': 'client_credentials'},
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Sentinel auth HTTP ${response.statusCode}');
    }
    return jsonDecode(response.body)['access_token'] as String;
  }
}