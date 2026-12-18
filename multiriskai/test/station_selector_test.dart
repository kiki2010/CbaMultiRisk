import 'package:flutter_test/flutter_test.dart';

import 'package:multiriskai/models/station_models.dart';
import 'package:multiriskai/services/station_selector.dart';

void main() {
  const selector = StationSelector();

  final now = DateTime.utc(2026, 12, 18, 12);

  NearbyStation createStation({
    required String id,
    DateTime? lastUpdateUtc,
    double distanceKm = 1,
  }) {
    return NearbyStation(
      station: WeatherStation(
        id: id,
        name: 'Station $id',
        latitude: -31.4,
        longitude: -64.5,
        source: 'Weather Underground',
        lastUpdateUtc: lastUpdateUtc,
        fetchedAtUtc: now,
      ),
      distanceKm: distanceKm,
    );
  }

  group('StationSelector', () {
    test('selects the freshest station', () {
      final stations = [
        createStation(
          id: 'A',
          lastUpdateUtc: now.subtract(const Duration(minutes: 10)),
        ),
        createStation(
          id: 'B',
          lastUpdateUtc: now.subtract(const Duration(minutes: 5)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result?.station.id, 'B');
    });

    test('accepts an update exactly 30 minutes old', () {
      final stations = [
        createStation(
          id: 'A',
          lastUpdateUtc: now.subtract(const Duration(minutes: 30)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result?.station.id, 'A');
    });

    test('rejects an update older than 30 minutes', () {
      final stations = [
        createStation(
          id: 'A',
          lastUpdateUtc: now.subtract(const Duration(minutes: 31)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result, isNull);
    });

    test('rejects future updates', () {
      final stations = [
        createStation(
          id: 'A',
          lastUpdateUtc: now.add(const Duration(minutes: 1)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result, isNull);
    });

    test('ignores stations without lastUpdateUtc', () {
      final stations = [
        createStation(id: 'A'),
        createStation(
          id: 'B',
          lastUpdateUtc: now.subtract(const Duration(minutes: 8)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result?.station.id, 'B');
    });

    test('returns null when no station has a valid update', () {
      final stations = [
        createStation(id: 'A'),
        createStation(
          id: 'B',
          lastUpdateUtc: now.subtract(const Duration(minutes: 45)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(result, isNull);
    });

    test('returns null when the list is empty', () {
      final result = selector.selectFreshest(
        stations: [],
      );

      expect(result, isNull);
    });

    test('does not select a station outside the received list', () {
      final stations = [
        createStation(
          id: 'A',
          lastUpdateUtc: now.subtract(const Duration(minutes: 20)),
        ),
        createStation(
          id: 'B',
          lastUpdateUtc: now.subtract(const Duration(minutes: 10)),
        ),
      ];

      final result = selector.selectFreshest(
        stations: stations,
      );

      expect(
        ['A', 'B'],
        contains(result?.station.id),
      );
    });
  });
}