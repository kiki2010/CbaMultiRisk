/*
GeoTiff Decoder
  File location: ../lib/services/geotiff_decoder.dart
  Date: 17 / 12 / 2026

  Comments: Addapted for NDVI & NDMI
  
  Made by 'Kiki' 🙊
*/

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/geo_models.dart';
import '../models/ndvi_models.dart';

class GeoTiffDecoder {
  SpectralIndexRaster decode({
    required Uint8List bytes,
    required GeoBound bounds,
    required SpectralIndexType indexType,
  }) {
    final decoder = img.TiffDecoder();
    final image = decoder.decode(bytes);

    if (image == null) {
      throw Exception('No se pudo decodificar el archivo GeoTIFF.');
    }

    if (image.numChannels != 1) {
      throw Exception(
        'Se esperaba un GeoTIFF de una banda, '
        'pero se encontraron ${image.numChannels}.',
      );
    }

    final width = image.width;
    final height = image.height;

    final values = Float32List(width * height);
    final validPixels = Uint8List(width * height);

    double minimum = double.infinity;
    double maximum = double.negativeInfinity;
    double sum = 0;
    int validCount = 0;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final index = y * width + x;

        final pixel = image.getPixel(x, y);
        final value = pixel.r.toDouble();

        if (!value.isFinite || value < -1 || value > 1) {
          continue;
        }

        values[index] = value;
        validPixels[index] = 1;

        if (value < minimum) minimum = value;
        if (value > maximum) maximum = value;

        sum += value;
        validCount++;
      }
    }

    if (validCount == 0) {
      throw Exception(
        'El GeoTIFF no contiene píxeles '
        '${indexType.name.toUpperCase()} válidos.',
      );
    }

    return SpectralIndexRaster(
      indexType: indexType,
      values: values,
      validPixels: validPixels,
      bounds: bounds,
      width: width,
      height: height,
      minimum: minimum,
      maximum: maximum,
      mean: sum / validCount,
    );
  }
}