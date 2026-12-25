/*
SMAP L4 Models
  File location: ../lib/models/smap_models.dart
  25/12/2026
  Made by kiki
*/
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

enum SmapVariable {
  surface('sm_surface_analysis', '0–5 cm'),
  rootzone('sm_rootzone_analysis', '0–100 cm');

  const SmapVariable(this.shortName, this.depthLabel);

  final String shortName;
  final String depthLabel;

  String get path => 'Analysis_Data/$shortName';
  String get uncertaintyPath => '${path}_ensstd';
}

const String smapUnit = 'm³/m³';

class SmapGrid {
  final int epsg;
  final int width, height;

  final double originX, originY, cellWidth, cellHeight;

  const SmapGrid({
    required this.epsg,
    required this.width,
    required this.height,
    required this.originX,
    required this.originY,
    required this.cellWidth,
    required this.cellHeight,
  }) : assert(epsg == 6933 || epsg == 4326);

  static const double _a = 6378137.0;
  static const double _e = 0.0818191908426215;
  static const double _e2 = _e * _e;

  static final double _k0 = math.cos(math.pi / 6) / math.sqrt(1 - _e2 * 0.25);

  static double _q(double sinPhi) =>
      (1 - _e2) *
      (sinPhi / (1 - _e2 * sinPhi * sinPhi) -
          math.log((1 - _e * sinPhi) / (1 + _e * sinPhi)) / (2 * _e));

  double xOfLon(double lon) =>
      epsg == 4326 ? lon : _a * _k0 * lon * math.pi / 180;

  double yOfLat(double lat) => epsg == 4326
      ? lat
      : _a * _q(math.sin(lat * math.pi / 180)) / (2 * _k0);

  double lonOfX(double x) => epsg == 4326 ? x : x / (_a * _k0) * 180 / math.pi;

  double latOfY(double y) {
    if (epsg == 4326) return y;
    final beta = math.asin((2 * y * _k0 / (_a * _q(1))).clamp(-1.0, 1.0));
    const e4 = _e2 * _e2, e6 = e4 * _e2;
    final phi = beta +
        (_e2 / 3 + 31 * e4 / 180 + 517 * e6 / 5040) * math.sin(2 * beta) +
        (23 * e4 / 360 + 251 * e6 / 3780) * math.sin(4 * beta) +
        (761 * e6 / 45360) * math.sin(6 * beta);
    return phi * 180 / math.pi;
  }

  ({double west, double south, double east, double north}) cellBounds(
    int col,
    int row,
  ) =>
      (
        west: lonOfX(originX + col * cellWidth),
        east: lonOfX(originX + (col + 1) * cellWidth),
        north: latOfY(originY - row * cellHeight),
        south: latOfY(originY - (row + 1) * cellHeight),
      );

  ({int col, int row})? cellAt(LatLng point) {
    final col = ((xOfLon(point.longitude) - originX) / cellWidth).floor();
    final row = ((originY - yOfLat(point.latitude)) / cellHeight).floor();
    if (col < 0 || col >= width || row < 0 || row >= height) return null;
    return (col: col, row: row);
  }
}

class SmapStats {
  final double minimum, maximum, mean;
  final int sampleCount;

  const SmapStats({
    required this.minimum,
    required this.maximum,
    required this.mean,
    required this.sampleCount,
  });
}

class SmapRaster {
  final SmapVariable variable;
  final SmapGrid grid;
  final Float32List values;
  final Uint8List validPixels;
  final double noDataValue;

  final DateTime startUtc, endUtc;
  final String granuleId;

  final Float32List? uncertainty;

  SmapRaster({
    required this.variable,
    required this.grid,
    required this.values,
    required this.validPixels,
    required this.noDataValue,
    required this.startUtc,
    required this.endUtc,
    required this.granuleId,
    this.uncertainty,
  })  : assert(values.length == grid.width * grid.height),
        assert(validPixels.length == grid.width * grid.height),
        assert(startUtc.isUtc && endUtc.isUtc);

  double? valueAt(int col, int row) {
    if (col < 0 || col >= grid.width || row < 0 || row >= grid.height) {
      return null;
    }
    final i = row * grid.width + col;
    return validPixels[i] == 0 ? null : values[i];
  }

  double? valueAtPoint(LatLng point) {
    final cell = grid.cellAt(point);
    return cell == null ? null : valueAt(cell.col, cell.row);
  }

  SmapStats? statsFor(List<LatLng> ring) {
    var minimum = double.infinity, maximum = double.negativeInfinity;
    var sum = 0.0;
    var count = 0;

    for (var row = 0; row < grid.height; row++) {
      for (var col = 0; col < grid.width; col++) {
        final value = valueAt(col, row);
        if (value == null || !_intersects(ring, grid.cellBounds(col, row))) {
          continue;
        }
        minimum = math.min(minimum, value);
        maximum = math.max(maximum, value);
        sum += value;
        count++;
      }
    }

    if (count == 0) return null;
    return SmapStats(
      minimum: minimum,
      maximum: maximum,
      mean: sum / count,
      sampleCount: count,
    );
  }

  static bool _intersects(
    List<LatLng> ring,
    ({double west, double south, double east, double north}) cell,
  ) {
    var poly = [for (final p in ring) (x: p.longitude, y: p.latitude)];

    for (final inside in <double Function(({double x, double y}))>[
      (p) => p.x - cell.west,
      (p) => cell.east - p.x,
      (p) => p.y - cell.south,
      (p) => cell.north - p.y,
    ]) {
      final out = <({double x, double y})>[];
      for (var i = 0; i < poly.length; i++) {
        final a = poly[i], b = poly[(i + 1) % poly.length];
        final da = inside(a), db = inside(b);
        if (da >= 0) out.add(a);
        if (da * db < 0) {
          final t = da / (da - db);
          out.add((x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)));
        }
      }
      poly = out;
    }

    var area = 0.0;
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      area += (a.x - cell.west) * (b.y - cell.south) -
          (b.x - cell.west) * (a.y - cell.south);
    }
    return area.abs() > 1e-10;
  }
}