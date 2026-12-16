/*
NDVI image render
  File location: ../lib/services/ndvi_image_render.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 📸
*/

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/ndvi_models.dart';

class NdviImageRenderer {
  Uint8List render(NdviRaster raster) {
    final output = img.Image(
      width: raster.width,
      height: raster.height,
      numChannels: 4,
    );

    for (int y = 0; y < raster.height; y++) {
      for (int x = 0; x < raster.width; x++) {
        final index = y * raster.width + x;

        if (raster.validPixels[index] == 0) {
          output.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }

        final value = raster.values[index];
        final color = _colorForNdvi(value);

        output.setPixelRgba(
          x,
          y,
          color.$1,
          color.$2,
          color.$3,
          190,
        );
      }
    }

    return Uint8List.fromList(img.encodePng(output));
  }

  (int, int, int) _colorForNdvi(double value) {
    final stops = [
      (-1.0, (120, 55, 30)),
      (0.0, (210, 180, 90)),
      (0.3, (220, 230, 120)),
      (0.6, (100, 180, 75)),
      (1.0, (20, 100, 40)),
    ];

    final ndvi = value.clamp(-1.0, 1.0);

    for (int i = 0; i < stops.length - 1; i++) {
      final lower = stops[i];
      final upper = stops[i + 1];

      if (ndvi >= lower.$1 && ndvi <= upper.$1) {
        final t = (ndvi - lower.$1) /
            (upper.$1 - lower.$1);

        final red = _interpolate(lower.$2.$1, upper.$2.$1, t);
        final green = _interpolate(lower.$2.$2, upper.$2.$2, t);
        final blue = _interpolate(lower.$2.$3, upper.$2.$3, t);

        return (red, green, blue);
      }
    }

    return (20, 100, 40);
  }

  int _interpolate(int start, int end, double t) {
    return (start + (end - start) * t).round();
  }
}
