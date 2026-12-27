/*
GeoTiff Decoder (Multi-band + Temporal Composite)
  File location: ../lib/services/geotiff_decoder.dart
  Date: 22 / 12 / 2026

  Made by 'Kiki' 🙊
*/
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../models/geo/geo_models.dart';
import '../../models/satellite/spectral_index_models.dart';

class DecodedMultiIndex {
  final Map<SpectralIndexType, SpectralIndexRaster> rasters;
  final double validFraction;
  final int width;
  final int height;

  const DecodedMultiIndex({
    required this.rasters,
    required this.validFraction,
    required this.width,
    required this.height,
  });

  bool isUsable({double minValidFraction = 0.25}) =>
      validFraction >= minValidFraction;
}

class GeoTiffDecoder {
  static const List<SpectralIndexType> bandOrder = [
    SpectralIndexType.ndvi,
    SpectralIndexType.ndmi,
    SpectralIndexType.ndwi,
  ];

  DecodedMultiIndex decodeMultiBand({
    required Uint8List bytes,
    required GeoBound bounds,
    DateTime? acquisitionDate,
  }) {
    final image = _decodeImage(bytes);

    _validateDimensions(image);

    if (image.numChannels < 3) {
      throw Exception(
        'Se esperaban 3 bandas espectrales, '
        'pero se encontraron ${image.numChannels}.',
      );
    }

    final width = image.width;
    final height = image.height;
    final totalPixels = width * height;

    final valuesByBand = [
      for (var b = 0; b < 3; b++) Float32List(totalPixels),
    ];

    final validPixels = Uint8List(totalPixels);
    final stats = _createStats(3);

    var validCount = 0;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        final pixel = image.getPixel(x, y);

        final values = [
          pixel.r.toDouble(),
          pixel.g.toDouble(),
          pixel.b.toDouble(),
        ];

        if (!_areValidIndices(values)) {
          continue;
        }

        validPixels[index] = 1;
        validCount++;

        for (var band = 0; band < 3; band++) {
          final value = values[band];

          valuesByBand[band][index] = value;
          _updateStats(stats, band, value);
        }
      }
    }

    final rasters = <SpectralIndexType, SpectralIndexRaster>{};

    for (var band = 0; band < 3; band++) {
      final type = bandOrder[band];

      rasters[type] = _buildRaster(
        type: type,
        values: valuesByBand[band],
        validPixels: validPixels,
        stats: stats,
        band: band,
        bounds: bounds,
        width: width,
        height: height,
        acquisitionDate: acquisitionDate,
      );
    }

    final validFraction =
        totalPixels == 0 ? 0.0 : validCount / totalPixels;

    debugPrint(
      '[GeoTiffDecoder] Escena individual: '
      '${width}x$height | '
      'válidos=${(validFraction * 100).toStringAsFixed(1)}%',
    );

    return DecodedMultiIndex(
      rasters: rasters,
      validFraction: validFraction,
      width: width,
      height: height,
    );
  }

  TemporalSpectralComposite decodeComposite({
    required Uint8List bytes,
    required GeoBound bounds,
    required DateTime periodStartUtc,
    required DateTime periodEndUtc,
  }) {
    final image = _decodeImage(bytes);

    _validateDimensions(image);

    if (image.numChannels < 4) {
      throw Exception(
        'El compuesto temporal necesita 4 bandas FLOAT32 '
        '(NDVI, NDMI, NDWI y antigüedad), '
        'pero se encontraron ${image.numChannels} canales.',
      );
    }

    final width = image.width;
    final height = image.height;
    final totalPixels = width * height;

    final samplePixel = image.getPixel(width ~/ 2, height ~/ 2);

    debugPrint(
      '[CompositeBands] '
      'NDVI=${samplePixel.r} | '
      'NDMI=${samplePixel.g} | '
      'NDWI=${samplePixel.b} | '
      'ageDays=${samplePixel.a}',
    );

    final ndviValues = Float32List(totalPixels);
    final ndmiValues = Float32List(totalPixels);
    final ndwiValues = Float32List(totalPixels);

    final ageDays = Float32List(totalPixels);
    final validPixels = Uint8List(totalPixels);

    final stats = _createStats(3);

    var validCount = 0;
    var minAge = double.infinity;
    var maxAge = double.negativeInfinity;
    var totalAge = 0.0;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final index = y * width + x;
        final pixel = image.getPixel(x, y);

        final ndvi = pixel.r.toDouble();
        final ndmi = pixel.g.toDouble();
        final ndwi = pixel.b.toDouble();
        final age = pixel.a.toDouble();

        final indexValues = [ndvi, ndmi, ndwi];

        if (!_areValidIndices(indexValues)) {
          continue;
        }

        if (!age.isFinite || age < 0) {
          continue;
        }

        validPixels[index] = 1;

        ndviValues[index] = ndvi;
        ndmiValues[index] = ndmi;
        ndwiValues[index] = ndwi;
        ageDays[index] = age;

        validCount++;

        _updateStats(stats, 0, ndvi);
        _updateStats(stats, 1, ndmi);
        _updateStats(stats, 2, ndwi);

        if (age < minAge) minAge = age;
        if (age > maxAge) maxAge = age;

        totalAge += age;
      }
    }

    final validFraction =
        totalPixels == 0 ? 0.0 : validCount / totalPixels;

    final ndviRaster = _buildRaster(
      type: SpectralIndexType.ndvi,
      values: ndviValues,
      validPixels: validPixels,
      stats: stats,
      band: 0,
      bounds: bounds,
      width: width,
      height: height,
    );

    final ndmiRaster = _buildRaster(
      type: SpectralIndexType.ndmi,
      values: ndmiValues,
      validPixels: validPixels,
      stats: stats,
      band: 1,
      bounds: bounds,
      width: width,
      height: height,
    );

    final ndwiRaster = _buildRaster(
      type: SpectralIndexType.ndwi,
      values: ndwiValues,
      validPixels: validPixels,
      stats: stats,
      band: 2,
      bounds: bounds,
      width: width,
      height: height,
    );

    final meanAge = validCount == 0 ? null : totalAge / validCount;

    debugPrint(
      '[GeoTiffDecoder] Compuesto temporal: '
      '${width}x$height | '
      'válidos=${(validFraction * 100).toStringAsFixed(1)}% | '
      'edadMin=${minAge.isFinite ? minAge.toStringAsFixed(2) : "N/A"} | '
      'edadMax=${maxAge.isFinite ? maxAge.toStringAsFixed(2) : "N/A"} | '
      'edadMedia=${meanAge?.toStringAsFixed(2) ?? "N/A"} días',
    );

    return TemporalSpectralComposite(
      ndvi: ndviRaster,
      ndmi: ndmiRaster,
      ndwi: ndwiRaster,
      ageDays: ageDays,
      validPixels: validPixels,
      bounds: bounds,
      width: width,
      height: height,
      periodStartUtc: periodStartUtc.toUtc(),
      periodEndUtc: periodEndUtc.toUtc(),
    );
  }

  img.Image _decodeImage(Uint8List bytes) {
    final decoder = img.TiffDecoder();
    final image = decoder.decode(bytes);

    if (image == null) {
      throw Exception(
        'No se pudo decodificar el archivo GeoTIFF.',
      );
    }

    debugPrint(
      '[GeoTiffDecoder] '
      '${image.width}x${image.height} | '
      'canales=${image.numChannels} | '
      'formato=${image.format} | '
      'tipo=${image.formatType} | '
      'bits=${image.bitsPerChannel}',
    );

    return image;
  }

  void _validateDimensions(img.Image image) {
    if (image.width <= 0 || image.height <= 0) {
      throw Exception('El GeoTIFF tiene dimensiones inválidas.');
    }
  }

  bool _areValidIndices(List<double> values) {
    if (values.length != 3) return false;

    for (final value in values) {
      if (!value.isFinite || value < -1 || value > 1) {
        return false;
      }
    }

    return true;
  }

  List<_BandStats> _createStats(int count) {
    return List.generate(count, (_) => _BandStats());
  }

  void _updateStats(
    List<_BandStats> stats,
    int band,
    double value,
  ) {
    final current = stats[band];

    if (value < current.minimum) {
      current.minimum = value;
    }

    if (value > current.maximum) {
      current.maximum = value;
    }

    current.sum += value;
    current.count++;
  }

  SpectralIndexRaster _buildRaster({
    required SpectralIndexType type,
    required Float32List values,
    required Uint8List validPixels,
    required List<_BandStats> stats,
    required int band,
    required GeoBound bounds,
    required int width,
    required int height,
    DateTime? acquisitionDate,
  }) {
    final current = stats[band];

    return SpectralIndexRaster(
      indexType: type,
      values: values,
      validPixels: validPixels,
      bounds: bounds,
      width: width,
      height: height,
      minimum: current.count == 0 ? null : current.minimum,
      maximum: current.count == 0 ? null : current.maximum,
      mean: current.count == 0 ? null : current.sum / current.count,
      acquisitionDate: acquisitionDate,
    );
  }
}

class _BandStats {
  double minimum = double.infinity;
  double maximum = double.negativeInfinity;
  double sum = 0;
  int count = 0;
}