/*
terrain geotiff decoder
  file location: lib\services\terrain_geotiff_decoder.dart

  21 / 12 / 2026

  MADE BY KIKI :P
*/

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:geoimage/geoimage.dart';
import '../../../models/geo/geo_models.dart';

class TerrainRaster {
  final int width;
  final int height;

  final Float32List elevations;
  final Uint8List validPixels;

  final double minElevation;
  final double maxElevation;
  final double meanElevation;
  final double noDataValue;

  final GeoInfo geoInfo;
  final GeoBound bounds;

  final double pixelWidthMeters;
  final double pixelHeightMeters;

  const TerrainRaster({
    required this.width,
    required this.height,
    required this.elevations,
    required this.validPixels,
    required this.minElevation,
    required this.maxElevation,
    required this.meanElevation,
    required this.noDataValue,
    required this.geoInfo,
    required this.bounds,
    required this.pixelWidthMeters,
    required this.pixelHeightMeters,
  });

  int get validPixelCount =>
      validPixels.where((value) => value == 1).length;

  double? elevationAt(int col, int row) {
    if (col < 0 || col >= width || row < 0 || row >= height) {
      return null;
    }

    final index = row * width + col;

    if (validPixels[index] == 0) return null;

    return elevations[index];
  }
}

class TerrainGeoTiffDecoder {
  TerrainRaster decode(String filePath) {
    final file = File(filePath);

    if (!file.existsSync()) {
      throw FileSystemException(
        'No se encontró el archivo GeoTIFF.',
        filePath,
      );
    }

    final raster = GeoRaster(file);
    raster.read();

    final geoInfo = raster.geoInfo;

    if (geoInfo == null ||
        geoInfo.cols == null ||
        geoInfo.rows == null) {
      throw StateError(
        'No se pudieron leer las dimensiones del GeoTIFF.',
      );
    }

    final width = geoInfo.cols!;
    final height = geoInfo.rows!;
    final noData = geoInfo.noValue ?? -9999.0;

    final elevations = Float32List(width * height);
    final validPixels = Uint8List(width * height);

    double minElevation = double.infinity;
    double maxElevation = double.negativeInfinity;
    double sumElevation = 0;

    int validCount = 0;

    for (int row = 0; row < height; row++) {
      for (int col = 0; col < width; col++) {
        final index = row * width + col;
        final value = raster.getDouble(col, row);

        if (!value.isFinite || value == noData) continue;

        elevations[index] = value;
        validPixels[index] = 1;

        if (value < minElevation) minElevation = value;
        if (value > maxElevation) maxElevation = value;

        sumElevation += value;
        validCount++;
      }
    }

    if (validCount == 0) {
      throw StateError(
        'El GeoTIFF no contiene elevaciones válidas.',
      );
    }

    final bounds = _readBounds(geoInfo);
    final pixelSize = _readPixelSizeMeters(geoInfo);

    return TerrainRaster(
      width: width,
      height: height,
      elevations: elevations,
      validPixels: validPixels,
      minElevation: minElevation,
      maxElevation: maxElevation,
      meanElevation: sumElevation / validCount,
      noDataValue: noData,
      geoInfo: geoInfo,
      bounds: bounds,
      pixelWidthMeters: pixelSize[0],
      pixelHeightMeters: pixelSize[1],
    );
  }

  GeoBound _readBounds(GeoInfo geoInfo) {
    if (!_isSupportedGeographicCrs(geoInfo.srid)) {
      throw UnsupportedError(
        'CRS geográfico no compatible. EPSG: ${geoInfo.srid}',
      );
    }

    final envelope = geoInfo.worldEnvelope;

    return GeoBound(
      west: envelope.getMinX(),
      east: envelope.getMaxX(),
      south: envelope.getMinY(),
      north: envelope.getMaxY(),
    );
  }

  List<double> _readPixelSizeMeters(GeoInfo geoInfo) {
    if (!_isSupportedGeographicCrs(geoInfo.srid)) {
      throw UnsupportedError(
        'CRS geográfico no compatible. EPSG: ${geoInfo.srid}',
      );
    }

    final xResolution = geoInfo.xRes?.abs();
    final yResolution = geoInfo.yRes?.abs();

    if (xResolution == null || yResolution == null) {
      throw StateError(
        'No se encontró la resolución del GeoTIFF.',
      );
    }

    final center = geoInfo.worldEnvelope.centre();

    if (center == null) {
      throw StateError('No se pudo obtener el centro del raster.');
    }

    final latitude = center.y;
    final latitudeRadians = latitude * (math.pi / 180);

    const metersPerDegreeLatitude = 110574.0;
    const metersPerDegreeLongitude = 111320.0;

    final pixelWidth =
        xResolution *
        metersPerDegreeLongitude *
        math.cos(latitudeRadians);

    final pixelHeight =
        yResolution * metersPerDegreeLatitude;

    return [pixelWidth, pixelHeight];
  }

  bool _isSupportedGeographicCrs(int? srid) {
    return srid == 4326 || srid == 4674;
  }
}
