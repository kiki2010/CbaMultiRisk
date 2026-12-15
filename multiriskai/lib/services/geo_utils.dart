import 'dart:math' as math;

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
}