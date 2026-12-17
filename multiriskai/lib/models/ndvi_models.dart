/*
Spectral Index Models
  File location: ../lib/models/ndvi_models.dart
  Date: 17 / 12 / 2026
  
  Comments: transformed into a common base for NDVI and NDMI

  Made by 'Kiki' 🌱
*/

import 'dart:typed_data';

import 'geo_models.dart';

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
  }) : assert(values.length == width * height),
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