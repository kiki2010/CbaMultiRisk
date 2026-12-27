/*
GPM API Client
  File location: ../lib/services/gpm_api_client.dart
  Date: 24 / 12 / 2026 🎄
  NASA PPS - IMERG Early V07B GIS
  Made by 'Kiki' 🌧️
*/

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../config/api_config.dart';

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

  static const String _filePrefix = '3B-HHR-E.MS.MRG.3IMERG.';

  static final RegExp _versionPattern = RegExp(r'\.V0[78][A-Z]?\.');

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

  Future<List<GpmFile>> listFiles({
    required int year,
    required int month,
  }) async {
    if (year < 1998 || year > 2100) {
      throw const GpmApiException('Invalid year');
    }

    if (month < 1 || month > 12) {
      throw const GpmApiException('Invalid month.');
    }

    final headers = _headers();

    final monthString = month.toString().padLeft(2, '0');
    final files = <String, GpmFile>{};

    for (final subPath in ['$year/$monthString/', '']) {
      final directoryUri = ApiConfig.gpmBaseUri.replace(
        path: '/text${ApiConfig.gpmGisPath}/$subPath'
      );

      final body = await _getListing(directoryUri, headers);

      for (final entry in body.split(RegExp(r'\s+'))) {
        if (!entry.endsWith('.zip')) continue;

        final name = entry.split('/').last;

        if (!name.startsWith(_filePrefix)) continue;
        if (!_versionPattern.hasMatch(name)) continue;

        final file = _parseFile(name: name, uri: ApiConfig.gpmBaseUri.resolve(entry));

        if (file != null && file.startUtc.year == year && file.startUtc.month == month) {
          files[name] = file;
        }
      }
    }

    return files.values.toList()
      ..sort((a, b) => a.startUtc.compareTo(b.startUtc));
  }

  Future<String> _getListing(
    Uri uri,
    Map<String, String> headers,
  ) async {
    late final http.Response response;

    try {
      response = await _client
        .get(uri, headers: headers)
        .timeout(timeout);
    } on Exception catch (e) {
      throw GpmApiException(
        'Could not connect to Nasa PPs: $e'
      );
    }

    print('[GPM DEBUG] HTTP ${response.statusCode}: $uri');

    if (response.statusCode == 401 ||
        response.statusCode == 403) {
      throw const GpmApiException(
        'PPS authentication failed. '
        'Check your registered email and NRT access.',
      );
    }

    if (response.statusCode == 404) return '';

    if (response.statusCode != 200) {
      throw GpmApiException(
        'PPS returned HTTP ${response.statusCode}.',
      );
    }

    final body = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    ).trim();

    if (body.startsWith('<')) {
      throw const GpmApiException(
        'Unexpected HTML response from PPS.',
      );
    }

    return body;
  }

  GpmFile? _parseFile({
    required String name,
    required Uri uri,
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

    return GpmFile(
      name: name,
      uri: uri,
      startUtc: startUtc,
      endUtc: endUtc,
      accumulationPeriod: _getAccumulationPeriod(name),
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

  static GpmFile? latestOf(List<GpmFile> files, String period) {
    GpmFile? lastest;

    for (final file in files) {
      if (file.accumulationPeriod != period) continue;
      if (lastest == null || file.endUtc.isAfter(lastest.endUtc)) {
        lastest = file;
      }
    }

    return lastest;
  }

  Future<List<int>> downloadFile(GpmFile file) async {
    final headers = {..._headers(), 'Accept': '*/*'};

    final response = await _client
      .get(file.uri, headers: headers)
      .timeout(timeout);

    if (response.statusCode != 200) {
      throw GpmApiException(
        'Download failed: HTTP: ${response.statusCode}'
      );
    }

    return response.bodyBytes;
  }

  void close() {
    _client.close();
  }
}