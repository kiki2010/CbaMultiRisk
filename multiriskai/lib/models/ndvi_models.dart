/*
NDVI Models
  File location: ../lib/models/ndvi_models.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 🌱
*/

import 'dart:typed_data';

import 'geo_models.dart';

class NdviRaster {
  final Float32List values;

  final Uint8List validPixels;

  final GeoBound bounds;

  final int width;
  final int height;

  final double? minimum;
  final double? maximum;
  final double? mean;

  final DateTime? acquisitionDate;

  const NdviRaster({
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
