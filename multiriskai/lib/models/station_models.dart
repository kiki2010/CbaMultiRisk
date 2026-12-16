/*
Stations Models
  File location: ../lib/models/station_models.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' ⛈️
*/

class WeatherStation {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String source;
  final int? qcStatus;
  final DateTime? observedAtUtc;
  final DateTime fetchedAtUtc;

  const WeatherStation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.source,
    required this.fetchedAtUtc,
    this.observedAtUtc,
    this.qcStatus,
  });
}

class NearbyStation {
  final WeatherStation station;
  final double distanceKm;

  const NearbyStation({
    required this.station,
    required this.distanceKm,
  });
}