/*
Spectral Index image render
  File location: ../lib/services/ndvi_image_render.dart
  Date: 22 / 12 / 2026
  Comment: Supports temporal composites. Palettes moved to static const.
  Made by 'Kiki' 📸
*/

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../../models/satellite/spectral_index_models.dart';

typedef _ColorStop = (double, (int, int, int));

class NdviImageRenderer {
  static const int paletteVersion = 2;

  static const int _opacity = 190;

  // NDVI: actividad de la vegetación.
  static const List<_ColorStop> _ndviStops = [
    (-1.0, (120, 55, 30)),
    (0.0, (210, 180, 90)),
    (0.3, (220, 230, 120)),
    (0.6, (100, 180, 75)),
    (1.0, (20, 100, 40)),
  ];

  // NDMI: humedad de la vegetación.
  static const List<_ColorStop> _ndmiStops = [
    (-1.0, (130, 65, 35)),
    (-0.3, (190, 120, 65)),
    (0.0, (225, 210, 120)),
    (0.3, (100, 180, 210)),
    (0.6, (35, 115, 190)),
    (1.0, (15, 55, 130)),
  ];

  // NDWI: detección de superficie de agua.
  static const List<_ColorStop> _ndwiStops = [
    (-1.0, (145, 75, 45)),
    (-0.3, (205, 145, 85)),
    (0.0, (225, 220, 175)),
    (0.2, (125, 195, 215)),
    (0.5, (40, 135, 195)),
    (1.0, (10, 55, 145)),
  ];

  Uint8List render(SpectralIndexRaster raster) {
    final output = img.Image(
      width: raster.width,
      height: raster.height,
      numChannels: 4,
    );

    final stops = _stopsFor(raster.indexType);
    final width = raster.width;
    final height = raster.height;

    for (int y = 0; y < height; y++) {
      final rowOffset = y * width;

      for (int x = 0; x < width; x++) {
        final index = rowOffset + x;

        if (raster.validPixels[index] == 0) {
          output.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }

        final value = raster.values[index];

        if (!value.isFinite) {
          output.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }

        final color = _interpolateStops(value, stops);

        output.setPixelRgba(
          x,
          y,
          color.$1,
          color.$2,
          color.$3,
          _opacity,
        );
      }
    }

    return Uint8List.fromList(img.encodePng(output));
  }

  Uint8List renderComposite(
    TemporalSpectralComposite composite,
    SpectralIndexType indexType,
  ) {
    final raster = composite.rasterFor(indexType);
    return render(raster);
  }

  List<_ColorStop> _stopsFor(SpectralIndexType indexType) {
    return switch (indexType) {
      SpectralIndexType.ndvi => _ndviStops,
      SpectralIndexType.ndmi => _ndmiStops,
      SpectralIndexType.nbr => _ndmiStops,
      SpectralIndexType.ndwi => _ndwiStops,
    };
  }

  (int, int, int) _interpolateStops(
    double value,
    List<_ColorStop> stops,
  ) {
    final normalized = value.clamp(-1.0, 1.0);

    for (int i = 0; i < stops.length - 1; i++) {
      final lower = stops[i];
      final upper = stops[i + 1];

      if (normalized >= lower.$1 && normalized <= upper.$1) {
        final t = (normalized - lower.$1) / (upper.$1 - lower.$1);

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