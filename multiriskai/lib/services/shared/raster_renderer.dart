/*
Raster Render

30 / 12 / 2026

Made by kiki
*/

import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../../models/satellite/spectral_index_models.dart';
import '../satellite/terrain/terrain_geotiff_decoder.dart';

typedef _ColorStop = (double, (int, int, int));

(int, int, int) _interpolateStops(
  double value,
  List<_ColorStop> stops, {
  required double min,
  required double max,
}) {
  final normalized = value.clamp(min, max);
  for (var i = 0; i < stops.length - 1; i++) {
    final lower = stops[i];
    final upper = stops[i + 1];
    if (normalized >= lower.$1 && normalized <= upper.$1) {
      final t = (normalized - lower.$1) / (upper.$1 - lower.$1);
      int lerp(int a, int b) => (a + (b - a) * t).round();
      return (
        lerp(lower.$2.$1, upper.$2.$1),
        lerp(lower.$2.$2, upper.$2.$2),
        lerp(lower.$2.$3, upper.$2.$3),
      );
    }
  }
  return stops.last.$2;
}

class NdviImageRenderer {
  static const int paletteVersion = 2;
  static const int _opacity = 190;

  static const List<_ColorStop> _ndviStops = [
    (-1.0, (120, 55, 30)),
    (0.0, (210, 180, 90)),
    (0.3, (220, 230, 120)),
    (0.6, (100, 180, 75)),
    (1.0, (20, 100, 40)),
  ];

  static const List<_ColorStop> _ndmiStops = [
    (-1.0, (130, 65, 35)),
    (-0.3, (190, 120, 65)),
    (0.0, (225, 210, 120)),
    (0.3, (100, 180, 210)),
    (0.6, (35, 115, 190)),
    (1.0, (15, 55, 130)),
  ];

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
    final stops = switch (raster.indexType) {
      SpectralIndexType.ndvi => _ndviStops,
      SpectralIndexType.ndmi || SpectralIndexType.nbr => _ndmiStops,
      SpectralIndexType.ndwi => _ndwiStops,
    };

    for (var y = 0; y < raster.height; y++) {
      final rowOffset = y * raster.width;
      for (var x = 0; x < raster.width; x++) {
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
        final color = _interpolateStops(value, stops, min: -1.0, max: 1.0);
        output.setPixelRgba(x, y, color.$1, color.$2, color.$3, _opacity);
      }
    }
    return Uint8List.fromList(img.encodePng(output));
  }

  Uint8List renderComposite(
    TemporalSpectralComposite composite,
    SpectralIndexType indexType,
  ) =>
      render(composite.rasterFor(indexType));
}

class TerrainRenderer {
  static const List<_ColorStop> _hypsometricStops = [
    (0.00, (34, 100, 65)),
    (0.20, (75, 145, 75)),
    (0.40, (145, 180, 85)),
    (0.60, (210, 195, 105)),
    (0.80, (190, 125, 75)),
    (1.00, (120, 75, 55)),
  ];

  static Uint8List render(TerrainRaster raster) {
    final total = raster.width * raster.height;
    if (raster.width <= 0 || raster.height <= 0) {
      throw ArgumentError('Raster is empty');
    }
    if (raster.elevations.length != total ||
        raster.validPixels.length != total) {
      throw ArgumentError('Raster no coincide con dimensiones');
    }
    if (!raster.validPixels.contains(1)) {
      throw ArgumentError('No hay pixeles validos');
    }
    if (!raster.minElevation.isFinite || !raster.maxElevation.isFinite) {
      throw ArgumentError('El rango de elevación no es valido');
    }

    final image = img.Image(
      width: raster.width,
      height: raster.height,
      numChannels: 4,
    );
    final range = raster.maxElevation - raster.minElevation;

    for (var y = 0; y < raster.height; y++) {
      for (var x = 0; x < raster.width; x++) {
        final index = y * raster.width + x;
        final elevation = raster.elevations[index];
        if (raster.validPixels[index] == 0 || !elevation.isFinite) {
          image.setPixelRgba(x, y, 0, 0, 0, 0);
          continue;
        }
        final normalized = range <= 0
            ? 0.5
            : ((elevation - raster.minElevation) / range).clamp(0.0, 1.0);
        final color = _interpolateStops(
          normalized,
          _hypsometricStops,
          min: 0.0,
          max: 1.0,
        );
        image.setPixelRgba(x, y, color.$1, color.$2, color.$3, 220);
      }
    }
    return Uint8List.fromList(img.encodePng(image));
  }
}