/*
Geo Models
  File location: ../lib/models/geo_models.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 🫪
*/

import 'station_models.dart';
import 'package:latlong2/latlong.dart';

class CoverageCircle {
  static const double defaultStationRadiusKm = 3.0; //Radio de cobertura promedio de una estación, varia entre 1 a 5 km según la región y tipo de terreno

  final double latitude;
  final double longitude;
  final double radiusKm;

  const CoverageCircle({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
  });

  factory CoverageCircle.fromStation(
    WeatherStation station, {
      double radiusKm = defaultStationRadiusKm,
  }) {
    return CoverageCircle(
      latitude: station.latitude,
      longitude: station.longitude,
      radiusKm: radiusKm
    );
  }

  double get radiusMeter => radiusKm * 1000;
}

class GeoBound {
  final double south;
  final double west;
  final double north;
  final double east;

  const GeoBound({
    required this.south, required this.north, required this.east, required this.west,
  });

  factory GeoBound.fromPoints(Iterable<LatLng> points) {
    final list = points.toList();
    assert(list.isNotEmpty, 'GeoBound.fromPoits requiere un punto por lo menos');

    var south = list.first.latitude;
    var north = list.first.latitude;
    var west = list.first.longitude;
    var east = list.first.longitude;

    for (final p in list) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    return GeoBound(south: south, north: north, east: east, west: west);
  }

  double get centerLatitude => (south + north) / 2;
  double get centerLongitude => (west + east) / 2;

  List<double> toList() => [west, south, east, north];
}

enum AoiKind {
  twoStations,

  singleStation,

  userOnly,
}

class AreaOfInterest {
  final AoiKind kind;
  final LatLng userPoint;

  final List<NearbyStation> stations;

  final List<LatLng> ring;

  final GeoBound bounds;
  final double areaKm2;

  const AreaOfInterest({
    required this.kind,
    required this.userPoint,
    required this.stations,
    required this.ring,
    required this.bounds,
    required this.areaKm2,
  });

  List<LatLng> get closedRing => [...ring, ring.first];

  Map<String, dynamic> toGeoJson() => {
    'type': 'Polygon',
    'coordinates': [
      [
        for (final p in closedRing) [p.longitude, p.latitude]
      ]
    ],
  };
}