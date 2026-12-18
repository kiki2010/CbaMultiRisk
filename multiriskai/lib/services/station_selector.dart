/*
Station Selector
  File location: ../lib/services/station_selector.dart
  Date: 18 / 12 / 2026

  Made by 'Kiki' :D
*/

import '../models/station_models.dart';

class StationSelector {
  const StationSelector();

  NearbyStation? selectFreshest({
    required List<NearbyStation> stations,
  }) {
    if (stations.isEmpty) return null;

    final sortedStations = [...stations];

    sortedStations.sort((a, b) {
      final aUpdate = a.station.lastUpdateUtc;
      final bUpdate = b.station.lastUpdateUtc;

      if (aUpdate == null && bUpdate == null) {
        return a.distanceKm.compareTo(b.distanceKm);
      }

      if (aUpdate == null) return 1;
      if (bUpdate == null) return -1;

      return bUpdate.compareTo(aUpdate);
    });

    return sortedStations.first;
  }
}