/*
Area of Interest (AoI not the same as AO3)
  File location: ../lib/services/aoi_service.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 🤓
*/

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../models/geo/geo_models.dart';
import '../../models/weather/station_models.dart';
import '../../services/shared/geo_utils.dart';

typedef _Pt = ({double x, double y});

class AoiService {
  final double coverageRadiusKm;
  final int circleSegments;

  static const int maxStations = 2;

  const AoiService({
    this.coverageRadiusKm = CoverageCircle.defaultStationRadiusKm,
    this.circleSegments = 64,
  });

  AreaOfInterest build({
    required double userLat,
    required double userLon,
    required List<NearbyStation> stations,
  }) {
    if (!GeoUtils.isValidCoordinate(userLat, userLon)) {
      throw ArgumentError('Coordenadas de usuario inválidas');
    }

    final valid = stations
        .where((s) => GeoUtils.isValidCoordinate(
              s.station.latitude,
              s.station.longitude,
            ))
        .toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));

    final selected = valid.take(maxStations).toList();

    final kind = switch (selected.length) {
      0 => AoiKind.userOnly,
      1 => AoiKind.singleStation,
      _ => AoiKind.twoStations,
    };

    final points = <_Pt>[(x: 0.0, y: 0.0)];

    if (selected.isEmpty) {
      points.addAll(_circlePoints(0, 0));
    } else {
      for (final item in selected) {
        final c = GeoUtils.projectToPlaneKm(
          centerLat: userLat,
          centerLon: userLon,
          lat: item.station.latitude,
          lon: item.station.longitude,
        );
        points.addAll(_circlePoints(c.x, c.y));
      }
    }

    final hull = _convexHull(points);

    final ring = hull.map((p) {
      final g = GeoUtils.unprojectFromPlaneKm(
        centerLat: userLat,
        centerLon: userLon,
        x: p.x,
        y: p.y,
      );
      return LatLng(g.latitude, g.longitude);
    }).toList();

    return AreaOfInterest(
      kind: kind,
      userPoint: LatLng(userLat, userLon),
      stations: List.unmodifiable(selected),
      ring: List.unmodifiable(ring),
      bounds: GeoBound.fromPoints(ring),
      areaKm2: _areaKm2(hull),
    );
  }

  List<_Pt> _circlePoints(double cx, double cy) {
    final r = coverageRadiusKm / math.cos(math.pi / circleSegments);
    return [
      for (var k = 0; k < circleSegments; k++)
        (
          x: cx + r * math.cos(2 * math.pi * k / circleSegments),
          y: cy + r * math.sin(2 * math.pi * k / circleSegments),
        ),
    ];
  }

  static List<_Pt> _convexHull(List<_Pt> input) {
    final sorted = [...input]..sort((a, b) {
        final c = a.x.compareTo(b.x);
        return c != 0 ? c : a.y.compareTo(b.y);
      });

    final pts = <_Pt>[];
    for (final p in sorted) {
      if (pts.isEmpty || p.x != pts.last.x || p.y != pts.last.y) pts.add(p);
    }
    if (pts.length < 3) return pts;

    double cross(_Pt o, _Pt a, _Pt b) =>
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

    final lower = <_Pt>[];
    for (final p in pts) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }

    final upper = <_Pt>[];
    for (final p in pts.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }

    lower.removeLast();
    upper.removeLast();
    return [...lower, ...upper];
  }

  static double _areaKm2(List<_Pt> poly) {
    var sum = 0.0;
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum.abs() / 2;
  }
}