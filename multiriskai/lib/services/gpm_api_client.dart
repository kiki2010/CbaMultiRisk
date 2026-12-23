/*
GPM API Client
  File location: ../lib/services/gpm_api_client.dart
  Date: 23 / 12 / 2026

  NASA PPS - IMERG Early V07B GIS
  Made by 'Kiki' 🌧️
*/

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class GpmFile {
  final String name;
  final Uri uri;
  final DateTime startUtc;
  final DateTime endUtc;
  final String accumulationPeriod;

  const GpmFile({
    required this.name,
    required this.uri,
    required this.startUtc,
    required this.endUtc,
    required this.accumulationPeriod,
  });

  @override
  String toString() =>
      '$name | $accumulationPeriod | '
      '${startUtc.toIso8601String()}';
}

class GpmApiException implements Exception {
  final String message;

  const GpmApiException(this.message);

  @override
  String toString() => 'GpmApiException: $message';
}

class GpmApiClient {
  final http.Client _client;
  final Duration timeout;

  GpmApiClient({
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  /// Builds the PPS text-directory URL for a specific month.
  Uri _directoryUri(int year, int month) {
    if (year < 1998 || year > 2100) {
      throw const GpmApiException('Invalid year.');
    }

    if (month < 1 || month > 12) {
      throw const GpmApiException('Invalid month.');
    }

    final monthString = month.toString().padLeft(2, '0');

    return ApiConfig.gpmBaseUri.replace(
      path: '/text/imerg/gis/early/$year/$monthString/*${ApiConfig.gpmVersion}*zip',
    );
  }

  /// Builds the actual product directory URL.
  Uri _productDirectoryUri(int year, int month) {
    final monthString = month.toString().padLeft(2, '0');

    return ApiConfig.gpmBaseUri.replace(
      path: '/imerg/gis/early/$year/$monthString/',
    );
  }

  /// PPS uses the registered email as both username and password.
  Map<String, String> _headers() {
    if (!ApiConfig.hasGpmCredentials) {
      throw const GpmApiException(
        'Missing PPS registration email.',
      );
    }

    final email = ApiConfig.gpmPpsEmail.toLowerCase();

    final credentials = base64Encode(
      utf8.encode('$email:$email'),
    );

    return {
      'Authorization': 'Basic $credentials',
      'Accept': 'text/plain',
    };
  }

  /// Retrieves and parses the files available for a given month.
  Future<List<GpmFile>> listFiles({
    required int year,
    required int month,
  }) async {
    final directoryUri = _directoryUri(year, month);
    final productDirectoryUri = _productDirectoryUri(year, month);

    late final http.Response response;

    try {
      response = await _client
          .get(
            directoryUri,
            headers: _headers(),
          )
          .timeout(timeout);
    } on Exception catch (e) {
      throw GpmApiException(
        'Could not connect to NASA PPS: $e',
      );
    }

    if (response.statusCode == 401 ||
        response.statusCode == 403) {
      throw const GpmApiException(
        'PPS authentication failed. '
        'Check your registered email and NRT access.',
      );
    }

    if (response.statusCode == 404) {
      return [];
    }

    if (response.statusCode != 200) {
      throw GpmApiException(
        'PPS returned HTTP ${response.statusCode}.',
      );
    }

    final body = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    ).trim();

    if (body.isEmpty) return [];

    if (body.startsWith('<')) {
      throw const GpmApiException(
        'Unexpected HTML response from PPS.',
      );
    }

    final files = <GpmFile>[];
    final seenNames = <String>{};

    for (final line in body.split(RegExp(r'\s+'))) {
      final entry = line.trim();

      if (entry.isEmpty) continue;

      final name = Uri.decodeComponent(
        entry.split('/').last,
      );

      if (!name.endsWith('.zip')) continue;

      if (!name.contains('.${ApiConfig.gpmVersion}.')) {
        continue;
      }

      if (!name.startsWith('3B-HHR-E.MS.MRG.3IMERG.')) {
        continue;
      }

      if (!seenNames.add(name)) continue;

      final parsed = _parseFile(
        name: name,
        directoryUri: productDirectoryUri,
      );

      if (parsed != null) {
        files.add(parsed);
      }
    }

    files.sort(
      (a, b) => a.startUtc.compareTo(b.startUtc),
    );

    return files;
  }

  /// Extracts temporal information from an IMERG filename.
  GpmFile? _parseFile({
    required String name,
    required Uri directoryUri,
  }) {
    final match = RegExp(
      r'3IMERG\.(\d{8})-S(\d{6})-E(\d{6})\.',
    ).firstMatch(name);

    if (match == null) return null;

    final date = match.group(1)!;
    final startTime = match.group(2)!;
    final endTime = match.group(3)!;

    final startUtc = _parseUtc(date, startTime);
    var endUtc = _parseUtc(date, endTime);

    if (endUtc.isBefore(startUtc)) {
      endUtc = endUtc.add(const Duration(days: 1));
    }

    final period = _getAccumulationPeriod(name);

    return GpmFile(
      name: name,
      uri: directoryUri.resolve(name),
      startUtc: startUtc,
      endUtc: endUtc,
      accumulationPeriod: period,
    );
  }

  DateTime _parseUtc(String date, String time) {
    return DateTime.utc(
      int.parse(date.substring(0, 4)),
      int.parse(date.substring(4, 6)),
      int.parse(date.substring(6, 8)),
      int.parse(time.substring(0, 2)),
      int.parse(time.substring(2, 4)),
      int.parse(time.substring(4, 6)),
    );
  }

  String _getAccumulationPeriod(String name) {
    if (name.endsWith('.30min.zip')) return '30min';
    if (name.endsWith('.3hr.zip')) return '3hr';
    if (name.endsWith('.1day.zip')) return '1day';

    return 'unknown';
  }

  void close() {
    _client.close();
  }
}