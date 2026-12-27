/*
Spectral Index Models + Temporal Composite
  File location: ../lib/models/ndvi_models.dart
  Date: 22 / 12 / 2026

  Made by 'Kiki' 🌱
*/

import 'dart:typed_data';

import '../geo/geo_models.dart';

enum SpectralIndexType {
  ndvi,
  ndmi,
  nbr,
  ndwi,
}

class SpectralIndexRaster {
  final SpectralIndexType indexType;

  final Float32List values;
  final Uint8List validPixels;

  final GeoBound bounds;

  final int width;
  final int height;

  final double? minimum;
  final double? maximum;
  final double? mean;

  final DateTime? acquisitionDate;

  const SpectralIndexRaster({
    required this.indexType,
    required this.values,
    required this.validPixels,
    required this.bounds,
    required this.width,
    required this.height,
    this.minimum,
    this.maximum,
    this.mean,
    this.acquisitionDate,
  })  : assert(values.length == width * height),
        assert(validPixels.length == width * height);

  double? valueAt(int x, int y) {
    if (x < 0 || x >= width || y < 0 || y >= height) {
      return null;
    }

    final index = y * width + x;

    if (validPixels[index] == 0) {
      return null;
    }

    return values[index];
  }
}

class TemporalSpectralComposite {
  final SpectralIndexRaster ndvi;
  final SpectralIndexRaster ndmi;
  final SpectralIndexRaster ndwi;

  final Float32List ageDays;
  final Uint8List validPixels;

  final GeoBound bounds;

  final int width;
  final int height;

  final DateTime periodStartUtc;
  final DateTime periodEndUtc;
  final DateTime? newestAcquisitionUtc;
  final DateTime? oldestAcquisitionUtc;

  TemporalSpectralComposite({
    required this.ndvi,
    required this.ndmi,
    required this.ndwi,
    required this.ageDays,
    required this.validPixels,
    required this.bounds,
    required this.width,
    required this.height,
    required this.periodStartUtc,
    required this.periodEndUtc,
    this.newestAcquisitionUtc,
    this.oldestAcquisitionUtc,
  })  : assert(ageDays.length == width * height),
        assert(validPixels.length == width * height),
        assert(ndvi.width == width && ndvi.height == height),
        assert(ndmi.width == width && ndmi.height == height),
        assert(ndwi.width == width && ndwi.height == height);

  double get validFraction {
    if (validPixels.isEmpty) return 0;

    var validCount = 0;

    for (final value in validPixels) {
      if (value != 0) validCount++;
    }

    return validCount / validPixels.length;
  }

  int get validPixelCount {
    var count = 0;

    for (final value in validPixels) {
      if (value != 0) count++;
    }

    return count;
  }

  double? ageAt(int x, int y) {
    if (x < 0 || x >= width || y < 0 || y >= height) {
      return null;
    }

    final index = y * width + x;

    if (validPixels[index] == 0) {
      return null;
    }

    final age = ageDays[index];

    if (!age.isFinite || age < 0) {
      return null;
    }

    return age;
  }

  double? get meanAgeDays {
    var total = 0.0;
    var count = 0;

    for (var i = 0; i < ageDays.length; i++) {
      if (validPixels[i] == 0) continue;

      final age = ageDays[i];

      if (!age.isFinite || age < 0) continue;

      total += age;
      count++;
    }

    if (count == 0) return null;

    return total / count;
  }

  double? get maximumAgeDays {
    double? maximum;

    for (var i = 0; i < ageDays.length; i++) {
      if (validPixels[i] == 0) continue;

      final age = ageDays[i];

      if (!age.isFinite || age < 0) continue;

      if (maximum == null || age > maximum) {
        maximum = age;
      }
    }

    return maximum;
  }

  SpectralIndexRaster rasterFor(SpectralIndexType type) {
    switch (type) {
      case SpectralIndexType.ndvi:
        return ndvi;

      case SpectralIndexType.ndmi:
        return ndmi;

      case SpectralIndexType.ndwi:
        return ndwi;

      case SpectralIndexType.nbr:
        throw UnsupportedError(
          'NBR todavía no forma parte del compuesto temporal.',
        );
    }
  }
}