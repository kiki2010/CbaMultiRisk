/*
Sentinel Hub Service (OAuth2 Cache + STAC Catalog + Temporal Composite)
  File location: ../lib/services/sentinel_hub.dart
  Date: 22 / 12 / 2026

  Made by 'Kiki' 😝
*/

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/geo_models.dart';

class SentinelAcquisition {
  final String id;
  final DateTime acquisitionDateUtc;
  final double? cloudCoverPercent;

  const SentinelAcquisition({
    required this.id,
    required this.acquisitionDateUtc,
    this.cloudCoverPercent,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'acquisitionDateUtc': acquisitionDateUtc.toUtc().toIso8601String(),
        'cloudCoverPercent': cloudCoverPercent,
      };

  factory SentinelAcquisition.fromJson(Map<String, dynamic> json) {
    return SentinelAcquisition(
      id: json['id'] as String,
      acquisitionDateUtc:
          DateTime.parse(json['acquisitionDateUtc'] as String).toUtc(),
      cloudCoverPercent: (json['cloudCoverPercent'] as num?)?.toDouble(),
    );
  }
}

class SentinelHubService {
  static const String evalscriptVersion = 'scl_v2_3index';
  static const String compositeEvalscriptVersion =
      'scl_v2_latest_valid_4band';

  static const Duration _authTimeout = Duration(seconds: 15);
  static const Duration _catalogTimeout = Duration(seconds: 15);
  static const Duration _processTimeout = Duration(seconds: 45);

  static const double _denominatorEpsilon = 0.000001;

  static const String _multiIndexEvalscript = '''
//VERSION=3

function setup() {
  return {
    input: ["B03", "B04", "B08", "B11", "SCL", "dataMask"],
    output: {
      bands: 3,
      sampleType: "FLOAT32"
    }
  };
}

function isValidPixel(sample) {
  return (
    sample.dataMask !== 0 &&
    sample.SCL !== 0 &&
    sample.SCL !== 1 &&
    sample.SCL !== 3 &&
    sample.SCL !== 8 &&
    sample.SCL !== 9 &&
    sample.SCL !== 10 &&
    sample.SCL !== 11
  );
}

function safeNormalizedDiff(a, b) {
  var denominator = a + b;

  if (
    !isFinite(a) ||
    !isFinite(b) ||
    Math.abs(denominator) < 0.000001
  ) {
    return NaN;
  }

  var result = (a - b) / denominator;

  if (!isFinite(result) || result < -1 || result > 1) {
    return NaN;
  }

  return result;
}

function evaluatePixel(sample) {
  if (!isValidPixel(sample)) {
    return [NaN, NaN, NaN];
  }

  var ndvi = safeNormalizedDiff(sample.B08, sample.B04);
  var ndmi = safeNormalizedDiff(sample.B08, sample.B11);
  var ndwi = safeNormalizedDiff(sample.B03, sample.B08);

  if (
    !isFinite(ndvi) ||
    !isFinite(ndmi) ||
    !isFinite(ndwi)
  ) {
    return [NaN, NaN, NaN];
  }

  return [ndvi, ndmi, ndwi];
}
''';

  static String _buildLatestValidCompositeEvalscript(
    DateTime referenceDateUtc,
  ) {
    final referenceTimestamp = referenceDateUtc.toUtc().millisecondsSinceEpoch;

    return '''
//VERSION=3

var REFERENCE_TIMESTAMP = $referenceTimestamp;
var MILLISECONDS_PER_DAY = 86400000;

function setup() {
  return {
    input: ["B03", "B04", "B08", "B11", "SCL", "dataMask"],
    output: {
      bands: 4,
      sampleType: "FLOAT32"
    },
    mosaicking: Mosaicking.ORBIT
  };
}

function preProcessScenes(collections) {
  collections.scenes.orbits.sort(function (a, b) {
    return new Date(b.dateFrom).getTime() -
           new Date(a.dateFrom).getTime();
  });

  return collections;
}

function isValidPixel(sample) {
  return (
    sample.dataMask !== 0 &&
    sample.SCL !== 0 &&
    sample.SCL !== 1 &&
    sample.SCL !== 3 &&
    sample.SCL !== 8 &&
    sample.SCL !== 9 &&
    sample.SCL !== 10 &&
    sample.SCL !== 11
  );
}

function safeNormalizedDiff(a, b) {
  var denominator = a + b;

  if (
    !isFinite(a) ||
    !isFinite(b) ||
    Math.abs(denominator) < 0.000001
  ) {
    return NaN;
  }

  var result = (a - b) / denominator;

  if (!isFinite(result) || result < -1 || result > 1) {
    return NaN;
  }

  return result;
}

function evaluatePixel(samples, scenes) {
  for (var i = 0; i < samples.length; i++) {
    var sample = samples[i];

    if (!isValidPixel(sample)) {
      continue;
    }

    var ndvi = safeNormalizedDiff(sample.B08, sample.B04);
    var ndmi = safeNormalizedDiff(sample.B08, sample.B11);
    var ndwi = safeNormalizedDiff(sample.B03, sample.B08);

    // Las tres bandas deben ser válidas en la misma observación.
    if (
      !isFinite(ndvi) ||
      !isFinite(ndmi) ||
      !isFinite(ndwi)
    ) {
      continue;
    }

    var acquisitionTime = new Date(
      scenes[i].dateFrom
    ).getTime();

    if (!isFinite(acquisitionTime)) {
      continue;
    }

    var ageDays = Math.max(
      0,
      (REFERENCE_TIMESTAMP - acquisitionTime) /
        MILLISECONDS_PER_DAY
    );

    return [ndvi, ndmi, ndwi, ageDays];
  }

  return [NaN, NaN, NaN, NaN];
}
''';
  }

  final http.Client _client;
  final String clientId;
  final String clientSecret;

  String? _cachedToken;
  DateTime? _tokenExpiresAtUtc;

  SentinelHubService({
    required this.clientId,
    required this.clientSecret,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<String> _getAccessToken() async {
    final nowUtc = DateTime.now().toUtc();

    if (_cachedToken != null &&
        _tokenExpiresAtUtc != null &&
        nowUtc.isBefore(_tokenExpiresAtUtc!)) {
      return _cachedToken!;
    }

    final credentials = base64Encode(
      utf8.encode('$clientId:$clientSecret'),
    );

    final response = await _client
        .post(
          ApiConfig.sentinelTokenUri,
          headers: {
            'Authorization': 'Basic $credentials',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: const {'grant_type': 'client_credentials'},
        )
        .timeout(_authTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Error de autenticación con Sentinel Hub: HTTP ${response.statusCode}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final token = data['access_token'] as String?;
    final expiresInSec = (data['expires_in'] as num?)?.toInt() ?? 600;

    if (token == null || token.isEmpty) {
      throw Exception(
        'La respuesta de Sentinel Hub no contiene access_token.',
      );
    }

    final safeSeconds =
        expiresInSec > 60 ? expiresInSec - 60 : expiresInSec;

    _cachedToken = token;
    _tokenExpiresAtUtc = nowUtc.add(
      Duration(seconds: safeSeconds),
    );

    debugPrint(
      '[SentinelAuth] Token renovado (expira en ${safeSeconds}s).',
    );

    return token;
  }

  Future<List<SentinelAcquisition>> searchAcquisitions({
    required GeoBound bounds,
    required DateTime from,
    required DateTime to,
    int limit = 15,
  }) async {
    if (from.isAfter(to)) {
      throw ArgumentError(
        'La fecha inicial no puede ser posterior a la fecha final.',
      );
    }

    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'Debe ser mayor que cero.');
    }

    final token = await _getAccessToken();

    final datetimeRange =
        '${from.toUtc().toIso8601String()}/${to.toUtc().toIso8601String()}';

    final requestBody = {
      'collections': ['sentinel-2-l2a'],
      'bbox': bounds.toList(),
      'datetime': datetimeRange,
      'limit': limit,
    };

    final response = await _client
        .post(
          ApiConfig.sentinelCatalogUri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(requestBody),
        )
        .timeout(_catalogTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Error consultando catálogo Sentinel Hub: '
        '${response.statusCode} - '
        '${utf8.decode(response.bodyBytes, allowMalformed: true)}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final features = decoded['features'] as List<dynamic>? ?? const [];

    final acquisitions = <SentinelAcquisition>[];

    for (final raw in features) {
      final feature = raw as Map<String, dynamic>;
      final id = feature['id'] as String?;

      final props =
          feature['properties'] as Map<String, dynamic>? ?? const {};

      final rawDatetime = props['datetime'] as String?;

      if (id == null || id.isEmpty || rawDatetime == null) {
        continue;
      }

      final parsedDate = DateTime.tryParse(rawDatetime)?.toUtc();

      if (parsedDate == null) {
        continue;
      }

      acquisitions.add(
        SentinelAcquisition(
          id: id,
          acquisitionDateUtc: parsedDate,
          cloudCoverPercent:
              (props['eo:cloud_cover'] as num?)?.toDouble(),
        ),
      );
    }

    acquisitions.sort(
      (a, b) => b.acquisitionDateUtc.compareTo(a.acquisitionDateUtc),
    );

    debugPrint(
      '[SentinelCatalog] ${acquisitions.length} adquisiciones encontradas.',
    );

    return acquisitions;
  }

  Future<Uint8List> fetchMultiIndexGeoTiffBytes({
    required GeoBound bounds,
    required DateTime acquisitionDateUtc,
    int width = 256,
    int height = 256,
  }) async {
    final utc = acquisitionDateUtc.toUtc();

    return _fetchGeoTiff(
      bounds: bounds,
      from: utc.subtract(const Duration(hours: 1)),
      to: utc.add(const Duration(hours: 1)),
      width: width,
      height: height,
      evalscript: _multiIndexEvalscript,
      mosaickingOrder: 'leastCC',
      label: 'escena individual',
    );
  }

  Future<Uint8List> fetchCompositeGeoTiffBytes({
    required GeoBound bounds,
    required DateTime from,
    required DateTime to,
    int width = 256,
    int height = 256,
  }) async {
    if (from.isAfter(to)) {
      throw ArgumentError(
        'La fecha inicial no puede ser posterior a la fecha final.',
      );
    }

    if (width < 1 || height < 1) {
      throw ArgumentError(
        'El ancho y el alto deben ser mayores que cero.',
      );
    }

    final fromUtc = from.toUtc();
    final toUtc = to.toUtc();

    return _fetchGeoTiff(
      bounds: bounds,
      from: fromUtc,
      to: toUtc,
      width: width,
      height: height,
      evalscript: _buildLatestValidCompositeEvalscript(toUtc),
      mosaickingOrder: 'mostRecent',
      label: 'compuesto temporal Latest Valid Pixel',
    );
  }

  Future<Uint8List> _fetchGeoTiff({
    required GeoBound bounds,
    required DateTime from,
    required DateTime to,
    required int width,
    required int height,
    required String evalscript,
    required String mosaickingOrder,
    required String label,
  }) async {
    if (width < 1 || height < 1) {
      throw ArgumentError(
        'El ancho y el alto deben ser mayores que cero.',
      );
    }

    final token = await _getAccessToken();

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
                'from': from.toIso8601String(),
                'to': to.toIso8601String(),
              },
              'mosaickingOrder': mosaickingOrder,
            },
          },
        ],
      },
      'output': {
        'width': width,
        'height': height,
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

    debugPrint(
      '[SentinelProcess] Solicitando $label '
      '(${width}x$height, ${from.toIso8601String()} '
      '→ ${to.toIso8601String()}).',
    );

    final response = await _client
        .post(
          ApiConfig.sentinelProcessUri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
            'Accept': 'image/tiff',
          },
          body: jsonEncode(requestBody),
        )
        .timeout(_processTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Error al obtener GeoTIFF ($label): '
        '${response.statusCode} - '
        '${utf8.decode(response.bodyBytes, allowMalformed: true)}',
      );
    }

    debugPrint(
      '[SentinelProcess] $label recibido: '
      '${response.bodyBytes.length} bytes.',
    );

    return response.bodyBytes;
  }

    Future<Uint8List> fetchBestSceneGeoTiffBytes({
      required GeoBound bounds,
      required DateTime from,
      required DateTime to,
      int width = 256,
      int height = 256,
    }) async {
      if (from.isAfter(to)) {
        throw ArgumentError(
          'La fecha inicial no puede ser posterior a la fecha final.',
        );
      }

      if (width < 1 || height < 1) {
        throw ArgumentError(
          'El ancho y el alto deben ser mayores que cero.',
        );
      }

      return _fetchGeoTiff(
        bounds: bounds,
        from: from.toUtc(),
        to: to.toUtc(),
        width: width,
        height: height,
        evalscript: _multiIndexEvalscript,
        mosaickingOrder: 'leastCC',
        label: 'mejor escena individual (menor nubosidad)',
      );
    }

  void dispose() {
    _client.close();
  }
}
