/*
Geo Utils
  File location: ../lib/services/geo_utils.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 🌎
*/
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

class GeoUtils {
  GeoUtils._();

  static const double earthRadiusKm = 6371.0;

  static double haversineKm( double lat1, double lon1, double lat2, double lon2) {
    final dlat = degToRadian(lat2 - lat1);
    final dlon = degToRadian(lon2 - lon1);

    final a = math.sin(dlat / 2) * math.sin(dlat / 2) +
      math.cos(degToRadian(lat1)) *
        math.cos(degToRadian(lat2)) *
        math.sin(dlon / 2) *
        math.sin(dlon / 2);
    
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));

    return earthRadiusKm * c;
  }

  static double degToRadian(double deg) => deg * (math.pi / 180);

  static bool isValidCoordinate(double? lat, double? lon) {
    if (lat == null ||  lon == null) return false;
    if (!lat.isFinite || !lon.isFinite) return false;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
    if (lat == 0.0 && lon == 0.0) return false;
    return true;
  }

  static double normalizeLongitude(double lon) => (lon + 180.0) % 360.0 - 180.0;

  static ({double x, double y}) projectToPlaneKm({
    required double centerLat,
    required double centerLon,
    required double lat,
    required double lon
  }) {
    final phi0 = degToRadian(centerLat);
    final phi = degToRadian(lat);
    final dLon = degToRadian(lon - centerLon);

    final sinPhi0 = math.sin(phi0);
    final cosPhi0 = math.cos(phi0);
    final sinPhi = math.sin(phi);
    final cosPhi = math.cos(phi);
    final cosDLon = math.cos(dLon);

    final px = cosPhi * math.sin(dLon);
    final py = cosPhi0 * sinPhi - sinPhi0 * cosPhi * cosDLon;
    final cosC = sinPhi0 * sinPhi + cosPhi0 * cosPhi * cosDLon;

    final sinC = math.sqrt(px * px + py * py);
    final c = math.atan2(sinC, cosC);
    final k = sinC < 1e-12 ? 1.0 : c / sinC;

    return (x: earthRadiusKm * k * px, y: earthRadiusKm * k * py);
  }

  static ({double latitude, double longitude}) unprojectFromPlaneKm({
    required double centerLat,
    required double centerLon,
    required double x,
    required double y,
  }) {
    final rho = math.sqrt(x * x + y * y);
    if (rho < 1e-12) {
      return (latitude: centerLat, longitude: normalizeLongitude(centerLon));
    }

    final c = rho / earthRadiusKm;
    final sinC = math.sin(c);
    final cosC = math.cos(c);
    final phi0 = degToRadian(centerLat);
    final sinPhi0 = math.sin(phi0);
    final cosPhi0 = math.cos(phi0);

    final sinPhi = math.max(
      -1.0,
      math.min(1.0, cosC * sinPhi0 + y * sinC * cosPhi0 / rho),
    );
    final phi = math.asin(sinPhi);
    final dLon = math.atan2(
      x * sinC,
      rho * cosPhi0 * cosC - y * sinPhi0 * sinC,
    );

    return (
      latitude: radianToDeg(phi),
      longitude: normalizeLongitude(centerLon + radianToDeg(dLon)),
    );
  }
}