/*
SMAP NASA Harmony API Client
  File location: ../lib/services/smap_api_client.dart
  25/12/2026
  Made by kiki 👾
*/

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;

import '../../../config/api_config.dart';

class SmapApiException implements Exception {
  final String message;
  final int? statusCode;

  const SmapApiException(this.message, {this.statusCode});

  @override
  String toString() => 'SmapApiException: $message';
}

class SmapApiClient {
  SmapApiClient({
    http.Client? client,
    this.pollInterval = const Duration(seconds: 3),
    this.jobTimeout = const Duration(minutes: 5),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration pollInterval;
  final Duration jobTimeout;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${ApiConfig.nasaEarthdataToken}',
        'Accept': 'application/json',
      };

  void _checkCredentials() {
    if (!ApiConfig.hasSmapCredentials) {
      throw const SmapApiException(
        'Falta configurar el token NASA Earthdata.',
      );
    }
  }

  Uri buildRangesetUri({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    required DateTime startUtc,
    required DateTime endUtc,
    required String variablePath,
  }) {
    if (minLat >= maxLat ||
        minLon >= maxLon ||
        minLat < -90 ||
        maxLat > 90 ||
        minLon < -180 ||
        maxLon > 180 ||
        !startUtc.isBefore(endUtc)) {
      throw const SmapApiException('Parámetros de consulta inválidos.');
    }

    if (![
      'Analysis_Data/sm_surface_analysis',
      'Analysis_Data/sm_rootzone_analysis',
    ].contains(variablePath)) {
      throw const SmapApiException('Variable SMAP no soportada.');
    }

    final query = <String, dynamic>{
      'format': 'image/tiff',
      'subset': [
        'lat($minLat:$maxLat)',
        'lon($minLon:$maxLon)',
        'time("${startUtc.toUtc().toIso8601String()}":"${endUtc.toUtc().toIso8601String()}")',
      ],
      'variable': variablePath,
    };

    return ApiConfig.smapRangesetUri.replace(
      query: Uri(queryParameters: query).query,
    );
  }

  Future<http.Response> submitRequest(Uri uri) async {
    _checkCredentials();

    try {
      final response = await _client.get(
        uri,
        headers: _headers,
      );

      if (response.statusCode == 200 ||
          response.statusCode == 202 ||
          response.statusCode == 303) {
        return response;
      }

     final body = response.body;
      debugPrint('[SMAP] HTTP: ${response.statusCode}');
      debugPrint('[SMAP] Content-Type: ${response.headers['content-type']}');
      debugPrint('[SMAP] Respuesta NASA: '
          '${body.length > 1500 ? body.substring(0, 1500) : body}');

      debugPrint('[SMAP] URL solicitada: ${uri.toString()}');

      throw SmapApiException(
        'NASA Harmony rechazó la solicitud (${response.statusCode}). '
        'Detalle: ${body.length > 500 ? body.substring(0, 500) : body}',
        statusCode: response.statusCode,
      );
    } on SmapApiException {
      rethrow;
    } catch (e) {
      throw SmapApiException('Error de conexión con NASA Harmony: $e');
    }
  }

  String? parseJobId(http.Response response) {
    final location = response.headers['location'];

    if (location != null && location.isNotEmpty) {
      final uri = Uri.parse(location);
      final segments = uri.pathSegments;
      final index = segments.indexOf('jobs');

      if (index >= 0 && index + 1 < segments.length) {
        return segments[index + 1];
      }
    }

    if (response.body.isNotEmpty) {
      try {
        final json = jsonDecode(response.body);

        if (json is Map<String, dynamic>) {
          final id = json['jobID'] ?? json['jobId'] ?? json['job_id'];
          if (id != null) return id.toString();
        }
      } catch (_) {}
    }

    return null;
  }
  
  Uri _jobUri(String jobId) => Uri.parse('${ApiConfig.smapHarmonyBaseUrl}/jobs/$jobId');

  Future<Map<String, dynamic>> getJobStatus(String jobId) async {
    _checkCredentials();

    final response = await _client.get(
      _jobUri(jobId),
      headers: _headers,
    );

    if (response.statusCode != 200) {
      throw SmapApiException(
        'Error consultando trabajo NASA (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw const SmapApiException('respuesta invalida');
    }

    return decoded;
  }

  Future<Map<String, dynamic>> waitForJob(String jobId) async {
    final stopwatch = Stopwatch()..start();
    var attempt = 0;

    debugPrint('[SMAP] Seguimiento iniciado: $jobId');

    while (stopwatch.elapsed < jobTimeout) {
      attempt++;

      debugPrint(
        '[SMAP] Consulta #$attempt | '
        'Job: $jobId | '
        '${stopwatch.elapsed.inSeconds}s',
      );

      final status = await getJobStatus(jobId).timeout(
        const Duration(seconds: 25),
      );

      debugPrint('[SMAP] HTTP 200 | Job: $jobId');

      final progress = status['progress'];
      final progressStatus =
          progress is Map ? progress['status'] : null;

      final state = (
        status['status'] ??
        status['state'] ??
        progressStatus ??
        ''
      ).toString().toLowerCase();

      debugPrint('[SMAP] Estado recibido: $state');
      debugPrint('[SMAP] Datos: $status');

      if (state == 'successful' ||
          state == 'completed' ||
          state == 'complete') {
        debugPrint('[SMAP] Trabajo completado.');
        return status;
      }

      if (state == 'failed' ||
          state == 'error' ||
          state == 'canceled' ||
          state == 'cancelled') {
        throw SmapApiException(
          'El procesamiento SMAP terminó con estado: $state',
        );
      }

      await Future.delayed(pollInterval);
    }

    throw const SmapApiException(
      'Tiempo de espera agotado para el procesamiento SMAP.',
    );
  }


  List<Uri> getDataLinks(Map<String, dynamic> job) {
    final links = job['links'];

    if (links is! List) return [];

    final result = <Uri>[];

    for (final item in links) {
      if (item is! Map) continue;

      final rel = item['rel']?.toString().toLowerCase() ?? '';
      final href = item['href']?.toString();

      if (href == null || href.isEmpty) continue;

      if (rel == 'data' || rel == 'results') {
        final uri = Uri.parse(href);

        if (uri.scheme == 'https' &&
            uri.host == Uri.parse(ApiConfig.smapHarmonyBaseUrl).host) {
          result.add(uri);
        }
      }
    }

    return result;
  }

  Future<Uint8List> downloadTiff(Uri uri) async {
    _checkCredentials();

    if (uri.scheme != 'https' ||
        uri.host != Uri.parse(ApiConfig.smapHarmonyBaseUrl).host) {
      throw const SmapApiException('URL de descarga no confiable.');
    }

    final response = await _client.get(
      uri,
      headers: {
        'Authorization': 'Bearer ${ApiConfig.nasaEarthdataToken}',
        'Accept': 'image/tiff, application/octet-stream',
      },
    );

    if (response.statusCode != 200) {
      throw SmapApiException(
        'Error descargando GeoTIFF (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.bodyBytes.isEmpty) {
      throw const SmapApiException('GeoTIFF vacío.');
    }

    return response.bodyBytes;
  }

  Future<List<Uint8List>> executeJob(Uri uri) async {
    final response = await submitRequest(uri);

    final bytes = response.bodyBytes;

    final isTiff = bytes.length >= 4 &&
        (
          (bytes[0] == 0x49 &&
              bytes[1] == 0x49 &&
              bytes[2] == 0x2A &&
              bytes[3] == 0x00) ||
          (bytes[0] == 0x4D &&
              bytes[1] == 0x4D &&
              bytes[2] == 0x00 &&
              bytes[3] == 0x2A)
        );

    if (response.statusCode == 200 && isTiff) {
      debugPrint('[SMAP] Respuesta TIFF directa recibida.');
      return [bytes];
    }

    debugPrint('[SMAP] Respuesta no TIFF.');
    debugPrint('[SMAP] Content-Type: ${response.headers['content-type']}');

    final jobId = parseJobId(response);

    if (jobId == null) {
      final body = response.body;

      debugPrint('[SMAP] No se encontró jobID.');
      debugPrint('[SMAP] Respuesta: '
          '${body.length > 1500 ? body.substring(0, 1500) : body}');

      throw const SmapApiException(
        'Harmony no devolvió un TIFF ni un jobID válido.',
      );
    }

    debugPrint('[SMAP] Job ID recibido: $jobId');

    final result = await waitForJob(jobId);

    debugPrint('[SMAP] Estado final: ${result['status']}');

    final links = getDataLinks(result);

    if (links.isEmpty) {
      debugPrint('[SMAP] Respuesta final del trabajo: $result');

      throw const SmapApiException(
        'El trabajo terminó, pero no devolvió enlaces de datos.',
      );
    }

    debugPrint('[SMAP] Enlaces encontrados: ${links.length}');

    final files = <Uint8List>[];

    for (final link in links) {
      final file = await downloadTiff(link);

      debugPrint('[SMAP] Archivo descargado: ${file.length} bytes');

      files.add(file);
    }

    return files;
  }


  void dispose() {
    _client.close();
  }
}