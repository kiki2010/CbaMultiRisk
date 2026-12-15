import 'station_models.dart';

class CoverageCircle {
  static const double defaultStationRadiusKm = 3.0; //Radio de covertura promedio de una estación, varia entre 1 a 5 km según la región y tipo de terreno

  final double latitude;
  final double longitude;
  final double radiusKm;

  const CoverageCircle({
    required this.latitude,
    required this.longitude,
    required this.radiusKm
  });

  factory CoverageCircle.fromStation(
    WeatherStation station, {
      double radiusKm = defaultStationRadiusKm,
  }) {
    return CoverageCircle(latitude: station.latitude, longitude: station.longitude, radiusKm: radiusKm);
  }

  double get radiusMeter => radiusKm * 1000;
}

class GeoBound {
  final double south;
  final double west;
  final double north;
  final double east;

  const GeoBound({
    required this.south, required this.north, required this.east, required this.west
  });
}

class AreaOfInterest {
  final double centerLatitude;
  final double centerLongitude;
  final double radiusKm;
  final GeoBound bounds;

  final NearbyStation anchorStation;

  const AreaOfInterest({
    required this.centerLatitude,
    required this.centerLongitude,
    required this.radiusKm,
    required this.anchorStation,
    required this.bounds,
  });

  double get radiusMeters => radiusKm * 1000;
}