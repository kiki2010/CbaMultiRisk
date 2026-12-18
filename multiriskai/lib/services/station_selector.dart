/*
STATION SELECTOR
  file location: ../lib/services/station_selector.dart

  18 / 12 / 2026

  made by Kiki :D
*/

import '../models/station_models.dart';

class StationSelector {
  static const Duration maxUpdateAge = Duration(minutes: 30);

  const StationSelector();

  NearbyStation? selectFreshest({
    required List<NearbyStation> stations,
    DateTime? nowUtc,
  }) {
    if (stations.isEmpty) return null;

    final now = (nowUtc ?? DateTime.now()).toUtc();

    final freshStations = stations.where((nearby) {
      final lastUpdate = nearby.station.lastUpdateUtc;

      if (lastUpdate == null) return false;

      final updateUtc = lastUpdate.toUtc();

      if (updateUtc.isAfter(now)) return false;

      return now.difference(updateUtc) <= maxUpdateAge;
    }).toList();

    if (freshStations.isEmpty) return null;

    freshStations.sort((a, b) {
      return b.station.lastUpdateUtc!
        .compareTo(a.station.lastUpdateUtc!);
    });

    return freshStations.first;
  }
}