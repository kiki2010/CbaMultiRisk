/*
Location Services
  File location: ../lib/services/location_service.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 📌
*/

import 'dart:async';      
import 'package:geolocator/geolocator.dart';

class UserLocation {
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime timestap;
  final bool isLastKnown;

  const UserLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestap,
    this.isLastKnown = false,
  });
}

enum LocationIssue {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unknown,
}

class LocationException implements Exception {
  final String message;
  final LocationIssue issue;

  const LocationException(
    this.message,
    this.issue,
  );

  @override
  String toString() => message;
}

class LocationService {
  Future<UserLocation> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw const LocationException(
        'El GPS esta desactivado'
        ,
        LocationIssue.serviceDisabled
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw const LocationException(
          'Permiso rechazado, necesitamos tu ubicación para funcionar'
          ,
          LocationIssue.serviceDisabled 
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Permiso rechazado para siempre'
        ,
        LocationIssue.permissionDeniedForever,
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        )
      );

      return UserLocation(latitude: position.latitude, longitude: position.longitude, accuracyMeters: position.accuracy, timestap: position.timestamp);
    } on TimeoutException {
      final lastKnown = await Geolocator.getLastKnownPosition();

      if (lastKnown != null) {
        return UserLocation(latitude: lastKnown.latitude, longitude: lastKnown.longitude, accuracyMeters: lastKnown.accuracy, timestap: lastKnown.timestamp, isLastKnown: true);
      }

      throw const LocationException('No se pudo obtener gps a tiempo', LocationIssue.timeout);
    } catch (e) {
      throw LocationException(
        'Error al obtener la ubicación: $e',
        LocationIssue.unknown,
      );
    }
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}