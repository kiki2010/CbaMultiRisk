/*
SMAP Soil Moisture Service
  File location: ../lib/services/smap_soil_moisture_service.dart
  25/12/2026
  Made by ki - 🦋🐛
*/

import '../../../models/geo/geo_models.dart';
import '../../../models/satellite/smap_models.dart';
import '../../satellite/smap/smap_api_client.dart';
import '../../satellite/smap/smap_geotiff_decoder.dart';

class SmapSoilMoistureService {
  SmapSoilMoistureService({
    SmapApiClient? apiClient,
    SmapGeoTiffDecoder? decoder,
  })  : _apiClient = apiClient ?? SmapApiClient(),
        _decoder = decoder ?? SmapGeoTiffDecoder();

  final SmapApiClient _apiClient;
  final SmapGeoTiffDecoder _decoder;

  Future<List<SmapRaster>> loadVariable({
    required GeoBound bounds,
    required SmapVariable variable,
    DateTime? startUtc,
    DateTime? endUtc,
  }) async {
    final now = DateTime.now().toUtc();

    final end = endUtc?.toUtc() ??
        DateTime.utc(now.year, now.month, now.day)
            .subtract(const Duration(days: 1));

    final start = startUtc?.toUtc() ??
        end.subtract(const Duration(days: 7));

    if (!start.isBefore(end)) {
      throw ArgumentError('El intervalo temporal no es válido.');
    }

    print('[SMAP] Variable: ${variable.shortName}');
    print('[SMAP] Desde: ${start.toIso8601String()}');
    print('[SMAP] Hasta: ${end.toIso8601String()}');

    final uri = _apiClient.buildRangesetUri(
      minLat: bounds.south,
      maxLat: bounds.north,
      minLon: bounds.west,
      maxLon: bounds.east,
      startUtc: start,
      endUtc: end,
      variablePath: variable.path,
    );

    final files = await _apiClient.executeJob(uri);

    if (files.isEmpty) {
      throw const SmapApiException(
        'NASA no devolvió archivos para esta consulta.',
      );
    }

    final rasters = <SmapRaster>[];

    for (var i = 0; i < files.length; i++) {
      final raster = _decoder.decode(
        bytes: files[i],
        variable: variable,
        startUtc: start,
        endUtc: end,
        granuleId: '${variable.shortName}_$i',
      );

      rasters.add(raster);
    }

    return rasters;
  }

  Future<({List<SmapRaster> surface, List<SmapRaster> rootzone})>
      loadBoth({
    required GeoBound bounds,
    DateTime? startUtc,
    DateTime? endUtc,
  }) async {
    final results = await Future.wait([
      loadVariable(
        bounds: bounds,
        variable: SmapVariable.surface,
        startUtc: startUtc,
        endUtc: endUtc,
      ),
      loadVariable(
        bounds: bounds,
        variable: SmapVariable.rootzone,
        startUtc: startUtc,
        endUtc: endUtc,
      ),
    ]);

    return (
      surface: results[0],
      rootzone: results[1],
    );
  }


  Future<void> testNasaConnection() async {
    print('========== SMAP TEST ==========');

    final now = DateTime.now().toUtc();

    final end = DateTime.utc(now.year, now.month, now.day,).subtract(const Duration(days: 1));
    final start = end.subtract(const Duration(days: 7));
    print('[SMAP] Período consultado:');
    print('[SMAP] Desde: ${start.toIso8601String()}');
    print('[SMAP] Hasta: ${end.toIso8601String()}');
    
    final uri = _apiClient.buildRangesetUri(
      minLat: -31.5,
      maxLat: -31.3,
      minLon: -64.6,
      maxLon: -64.3,
      startUtc: start,
      endUtc: end,
      variablePath: SmapVariable.surface.path,
    );

    print('Solicitando datos a NASA Harmony...');

    final files = await _apiClient.executeJob(uri);

    print('Archivos recibidos: ${files.length}');

    if (files.isEmpty) {
      print('NASA no devolvió archivos.');
      return;
    }

    print('========== SMAP GEOTIFF DECODE ==========');

    for (var i = 0; i < files.length; i++) {
      print('[SMAP] Decodificando archivo $i...');

      final raster = _decoder.decode(
        bytes: files[i],
        variable: SmapVariable.surface,
        startUtc: start,
        endUtc: end,
        granuleId: 'test_$i',
      );

      print('[SMAP] Granule: $i');
      print('[SMAP] Valores: ${raster.values.length}');
      print('[SMAP] Píxeles válidos: ${raster.validPixels}');

      print(
        '[SMAP] Valor central: '
        '${raster.values.isNotEmpty ? raster.values[raster.values.length ~/ 2] : null}',
      );
    }

    print('========== FIN SMAP TEST ==========');
  }

  void dispose() {
    _apiClient.dispose();
  }
}
