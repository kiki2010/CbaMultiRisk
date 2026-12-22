/*
Location Services
  File location: ../lib/services/location_service.dart
  Date: 22 / 12 / 2026
  Comment: Fixed a bug in permissions that occurred when the user denied the location permission.
  Made by 'Kiki' 📌
*/

import 'dart:async';      
import 'package:geolocator/geolocator.dart';

class UserLocation {
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime timestamp;
  final bool isLastKnown;

  const UserLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestamp,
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
        'The GPS is disabled'
        ,
        LocationIssue.serviceDisabled
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw const LocationException(
          'Permission denied, we need your location to function'
          ,
          LocationIssue.permissionDenied 
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Permission denied forever'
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

      return UserLocation(latitude: position.latitude, longitude: position.longitude, accuracyMeters: position.accuracy, timestamp: position.timestamp);
    } on TimeoutException {
      final lastKnown = await Geolocator.getLastKnownPosition();

      if (lastKnown != null) {
        return UserLocation(latitude: lastKnown.latitude, longitude: lastKnown.longitude, accuracyMeters: lastKnown.accuracy, timestamp: lastKnown.timestamp, isLastKnown: true);
      }

      throw const LocationException('Could not obtain GPS in time', LocationIssue.timeout);
    } catch (e) {
      throw LocationException(
        'Error retrieving location: $e',
        LocationIssue.unknown,
      );
    }
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}