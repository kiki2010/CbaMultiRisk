/*
terrain render
  file location: lib\services\terrain_renderer.dart

  27 / 12 / 2026
  MADE BY KIKI :P
*/

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'terrain_geotiff_decoder.dart';

class TerrainRenderer {
  static Uint8List render(TerrainRaster raster) {
    _validate(raster);

    final image = img.Image(
      width: raster.width,
      height: raster.height,
      numChannels: 4
    );

    final minElevation = raster.minElevation;
    final maxElevation = raster.maxElevation;
    final elevationRange = maxElevation - minElevation;

    for (int y = 0; y < raster.height; y++) {
      for (int x  = 0; x < raster.width; x++) {
        final index = y * raster.width + x;
        final elevation = raster.elevations[index];

        if (raster.validPixels[index] == 0 || !elevation.isFinite) {
          image.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }

        final normalized = elevationRange <= 0
          ? 0.5
          : ((elevation - minElevation) / elevationRange)
            .clamp(0.0, 1.0);
        
        final color = _hypsometricColor(normalized);

        image.setPixelRgba(x, y, color.$1, color.$2, color.$3, 220);
      }
    }

    return Uint8List.fromList(img.encodePng(image));
  }

  static void _validate(TerrainRaster raster) {
    if (raster.width <= 0 || raster.height <= 0) {
      throw ArgumentError('Raster is empty');
    }

    final total = raster.width * raster.height;
    if (raster.elevations.length != total || raster.validPixels.length != total) {
      throw ArgumentError('Raster no coincide con dimensiones');
    }

    if (!raster.validPixels.contains(1)) {
      throw ArgumentError('No hay pixeles validos');
    }

    if (!raster.minElevation.isFinite || !raster.maxElevation.isFinite) {
      throw ArgumentError('El rango de elevación no es valido');
    }
  }

  static (int, int, int) _hypsometricColor(double value) {
    const stops = [
      (0.00, 34, 100, 65),
      (0.20, 75, 145, 75),
      (0.40, 145, 180, 85),
      (0.60, 210, 195, 105),
      (0.80, 190, 125, 75),
      (1.00, 120, 75, 55),
    ];

    for (int i = 0; i < stops.length - 1; i++) {
      final current = stops[i];
      final next = stops[i + 1];

      if (value >= current.$1 && value <= next.$1) {
        final t = (value - current.$1) / (next.$1 - current.$1);

        int interpolate(int a, int b) {
          return (a + (b - a) * t).round();
        }

        return (
          interpolate(current.$2, next.$2),
          interpolate(current.$3, next.$3),
          interpolate(current.$4, next.$4),
        );
      }
    }

    return (120, 75, 55);
  }
}