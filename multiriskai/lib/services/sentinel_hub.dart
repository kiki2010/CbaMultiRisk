// sentinel_hub.dart

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/sentinel_hub_config.dart';
import '../models/geo_models.dart';
import '../models/ndvi_models.dart';

class SentinelHubService {
  final http.Client _client;

  SentinelHubService({
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<NdviRaster> getNvdi({
    required AreaOfInterest aoi,
    required DateTime from,
    required DateTime to, 
  }) async {
    final response = await _client.post(
      SentinelHubConfig.ndviUri,
      headers: {
        'Content-type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'aoi': aoi.toGeoJson(),
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(
        'error al obtener NDVI'
        '${response.statusCode} - ${response.body}'
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;

    return NdviRaster.fromJson(json);
  }

  void dispose() {
    _client.close();
  }
}