// ndvi_models.dart

import 'dart:convert';
import 'dart:typed_data';

import 'geo_models.dart';

class NdviRaster {
  final Uint8List imageBytes;
  final GeoBound bounds;
  
  final int width;
  final int height;

  final double? minimum;
  final double? maximum;
  final double? mean;

  final DateTime? acquisitionDate;

  const NdviRaster({
    required this.imageBytes,
    required this.bounds,
    required this.width,
    required this.height,
    this.minimum,
    this.maximum,
    this.mean,
    this.acquisitionDate
  });

  factory NdviRaster.fromJson(Map<String, dynamic> json) {
    final imageBase64 = json['imageBase64'] as String;

    final boundsJson = json['bounds'] as Map<String, dynamic>;

    return NdviRaster(
      imageBytes: base64Decode(imageBase64),

      bounds: GeoBound(
        west: (boundsJson['west'] as num).toDouble(),
        south: (boundsJson['south'] as num).toDouble(),
        east: (boundsJson['east'] as num).toDouble(),
        north: (boundsJson['north'] as num).toDouble(),
      ),

      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),

      maximum: (json['maximum'] as num?)?.toDouble(),
      minimum: (json['minimum'] as num?)?.toDouble(),
      mean: (json['mean'] as num?)?.toDouble(),

      acquisitionDate: json['acquisitionDate'] != null
        ? DateTime.parse(json['acquisitionDate'] as String)
        :null,
    );
  }
}