/*
Spectral Index image render
  File location: ../lib/services/ndvi_image_render.dart
  Date: 17 / 12 / 2026

  Comment: Addapted for NDMI

  Made by 'Kiki' 📸
*/

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/ndvi_models.dart';

class NdviImageRenderer {
  Uint8List render(SpectralIndexRaster raster) {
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

        final color = switch (raster.indexType) {
          SpectralIndexType.ndvi => _colorForNdvi(value),
          SpectralIndexType.ndmi => _colorForNdmi(value),
          SpectralIndexType.nbr => _colorForNdmi(value),
          SpectralIndexType.ndwi => _colorForNdwi(value),
        };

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

  // NDVI: actividad de la vegetación.
  (int, int, int) _colorForNdvi(double value) {
    final stops = [
      (-1.0, (120, 55, 30)),
      (0.0, (210, 180, 90)),
      (0.3, (220, 230, 120)),
      (0.6, (100, 180, 75)),
      (1.0, (20, 100, 40)),
    ];

    return _interpolateStops(value, stops);
  }

  // NDMI: humedad de la vegetación.
  (int, int, int) _colorForNdmi(double value) {
    final stops = [
      (-1.0, (130, 65, 35)),
      (-0.3, (190, 120, 65)),
      (0.0, (225, 210, 120)),
      (0.3, (100, 180, 210)),
      (0.6, (35, 115, 190)),
      (1.0, (15, 55, 130)),
    ];

    return _interpolateStops(value, stops);
  }

  // NDWI: detección de agua
  (int, int, int) _colorForNdwi(double value) {
    final stops = [
      (-1.0, (145, 75, 45)),
      (-0.3, (205, 145, 85)),
      (0.0, (225, 220, 175)),
      (0.2, (125, 195, 215)),
      (0.5, (40, 135, 195)),
      (1.0, (10, 55, 145)),
    ];
    return _interpolateStops(value, stops);
  }

  (int, int, int) _interpolateStops(
    double value,
    List<(double, (int, int, int))> stops,
  ) {
    final normalized = value.clamp(-1.0, 1.0);

    for (int i = 0; i < stops.length - 1; i++) {
      final lower = stops[i];
      final upper = stops[i + 1];

      if (normalized >= lower.$1 && normalized <= upper.$1) {
        final t = (normalized - lower.$1) /
            (upper.$1 - lower.$1);

        final red = _interpolate(lower.$2.$1, upper.$2.$1, t);
        final green = _interpolate(lower.$2.$2, upper.$2.$2, t);
        final blue = _interpolate(lower.$2.$3, upper.$2.$3, t);

        return (red, green, blue);
      }
    }

    return stops.last.$2;
  }

  int _interpolate(int start, int end, double t) {
    return (start + (end - start) * t).round();
  }
}