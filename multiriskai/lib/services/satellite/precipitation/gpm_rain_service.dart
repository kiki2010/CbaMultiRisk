/*
GPM Rain Service
  File location: ../lib/services/gpm_rain_service.dart
  Date: 24 / 12 / 2026

  Made by KIKI 🧙‍♀️🧙‍♂️
*/
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../models/geo/geo_models.dart';
import 'gpm_api_client.dart';

class GpmRainLayer {
  final Uint8List png;
  final double west, south, east, north;
  final double? mmAtUser;
  final double maxMm;
  final DateTime endUtc;

  const GpmRainLayer({
    required this.png,
    required this.west,
    required this.south,
    required this.east,
    required this.north,
    required this.mmAtUser,
    required this.maxMm,
    required this.endUtc,
  });
}

class GpmRainService {
  final _client = GpmApiClient();

  Future<GpmRainLayer> load({
    required double latitude,
    required double longitude,
    required GeoBound bounds,
    String period = '1day',
  }) async {
    final now = DateTime.now().toUtc();
    var files = await _client.listFiles(year: now.year, month: now.month);
    var latest = GpmApiClient.latestOf(files, period);

    if (latest == null) {
      final previous = DateTime.utc(now.year, now.month - 1);
      files = await _client.listFiles(
        year: previous.year,
        month: previous.month,
      );
      latest = GpmApiClient.latestOf(files, period);
    }

    if (latest == null) {
      throw const GpmApiException('No rain files available.');
    }

    final zip = await _client.downloadFile(latest);

    return compute(_buildLayer, (
      zip: zip,
      suffix: '.$period.tif',
      latitude: latitude,
      longitude: longitude,
      west: bounds.west,
      south: bounds.south,
      east: bounds.east,
      north: bounds.north,
      endUtc: latest.endUtc,
    ));
  }

  void dispose() => _client.close();
}

typedef _Job = ({
  List<int> zip,
  String suffix,
  double latitude,
  double longitude,
  double west,
  double south,
  double east,
  double north,
  DateTime endUtc,
});

GpmRainLayer _buildLayer(_Job job) {
  final entry = ZipDecoder()
      .decodeBytes(job.zip)
      .files
      .firstWhere((f) => f.name.endsWith(job.suffix));

  final tif = img.decodeTiff(
    Uint8List.fromList(entry.content as List<int>),
  );

  if (tif == null || tif.width != 3600 || tif.height != 1800) {
    throw const GpmApiException('Unexpected GeoTIFF format.');
  }

  double? mmAt(double lat, double lon) {
    final col = ((lon + 180) * 10).floor().clamp(0, 3599);
    final row = ((90 - lat) * 10).floor().clamp(0, 1799);
    final raw = tif.getPixel(col, row).r;

    return raw >= 29999 ? null : raw / 10;
  }

  const size = 256;
  final output = img.Image(width: size, height: size, numChannels: 4);
  var maxMm = 0.0;

  for (var y = 0; y < size; y++) {
    final lat = job.north - (y + 0.5) / size * (job.north - job.south);

    for (var x = 0; x < size; x++) {
      final lon = job.west + (x + 0.5) / size * (job.east - job.west);
      final mm = mmAt(lat, lon);

      if (mm == null || mm <= 0) continue;
      if (mm > maxMm) maxMm = mm;

      final (r, g, b) = _color(mm);
      output.setPixelRgba(x, y, r, g, b, 150);
    }
  }

  return GpmRainLayer(
    png: img.encodePng(output),
    west: job.west,
    south: job.south,
    east: job.east,
    north: job.north,
    mmAtUser: mmAt(job.latitude, job.longitude),
    maxMm: maxMm,
    endUtc: job.endUtc,
  );
}

(int, int, int) _color(double mm) {
  if (mm < 2) return (170, 220, 255);
  if (mm < 10) return (70, 160, 240);
  if (mm < 30) return (30, 80, 200);
  if (mm < 60) return (120, 50, 180);
  return (200, 30, 90);
}