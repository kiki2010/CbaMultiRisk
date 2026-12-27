import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:multiriskai/models/geo/geo_models.dart';
import 'package:multiriskai/models/weather/station_models.dart';
import 'package:multiriskai/services/shared/aoi_service.dart';
import 'package:multiriskai/services/shared/geo_utils.dart';

const _userLat = -31.424;
const _userLon = -64.497;

/// Crea una estación a (xKm, yKm) del usuario en el plano local.
NearbyStation _station(String id, double xKm, double yKm) {
  final g = GeoUtils.unprojectFromPlaneKm(
    centerLat: _userLat,
    centerLon: _userLon,
    x: xKm,
    y: yKm,
  );
  return NearbyStation(
    distanceKm:
        GeoUtils.haversineKm(_userLat, _userLon, g.latitude, g.longitude),
    station: WeatherStation(
      id: id,
      name: id,
      latitude: g.latitude,
      longitude: g.longitude,
      source: 'test',
      fetchedAtUtc: DateTime.utc(2026, 1, 1),
    ),
  );
}

/// Ray casting en el espacio lon/lat (válido a esta escala).
bool _inside(LatLng p, List<LatLng> ring) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final xi = ring[i].longitude, yi = ring[i].latitude;
    final xj = ring[j].longitude, yj = ring[j].latitude;
    final crosses = (yi > p.latitude) != (yj > p.latitude) &&
        p.longitude < (xj - xi) * (p.latitude - yi) / (yj - yi) + xi;
    if (crosses) inside = !inside;
  }
  return inside;
}

/// Área con signo: positiva si el anillo es antihorario.
double _signedArea(List<LatLng> ring) {
  var s = 0.0;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i];
    final b = ring[(i + 1) % ring.length];
    s += a.longitude * b.latitude - b.longitude * a.latitude;
  }
  return s / 2;
}

void main() {
  const service = AoiService();

  test('dos estaciones: contiene al usuario y ambos círculos', () {
    final s1 = _station('A', 4, 1);
    final s2 = _station('B', -2, 5);
    final aoi = service.build(
      userLat: _userLat,
      userLon: _userLon,
      stations: [s1, s2],
    );

    expect(aoi.kind, AoiKind.twoStations);
    expect(aoi.stations.length, 2);
    expect(_inside(LatLng(_userLat, _userLon), aoi.ring), isTrue);

    for (final s in [s1, s2]) {
      for (var deg = 0; deg < 360; deg += 5) {
        final rad = GeoUtils.degToRadian(deg.toDouble());
        final g = GeoUtils.unprojectFromPlaneKm(
          centerLat: s.station.latitude,
          centerLon: s.station.longitude,
          x: 2.98 * math.cos(rad),
          y: 2.98 * math.sin(rad),
        );
        expect(
          _inside(LatLng(g.latitude, g.longitude), aoi.ring),
          isTrue,
          reason: 'círculo de ${s.station.id} fuera del AOI a $deg°',
        );
      }
    }

    expect(_signedArea(aoi.ring), greaterThan(0)); // antihorario
    expect(aoi.areaKm2, greaterThan(2 * 28.0)); // mayor que dos círculos de 3 km
    expect(aoi.bounds.south, lessThan(aoi.bounds.north));
    expect(aoi.bounds.west, lessThan(aoi.bounds.east));
  });

  test('una estación', () {
    final aoi = service.build(
      userLat: _userLat,
      userLon: _userLon,
      stations: [_station('A', 4, 1)],
    );
    expect(aoi.kind, AoiKind.singleStation);
    expect(aoi.stations.length, 1);
    expect(_inside(LatLng(_userLat, _userLon), aoi.ring), isTrue);
  });

  test('sin estaciones: círculo de ~28,3 km² alrededor del usuario', () {
    final aoi = service.build(
      userLat: _userLat,
      userLon: _userLon,
      stations: const [],
    );
    expect(aoi.kind, AoiKind.userOnly);
    expect(aoi.areaKm2, closeTo(28.3, 0.5));
  });

  test('coordenadas de usuario inválidas lanzan ArgumentError', () {
    expect(
      () => service.build(userLat: 999, userLon: 0, stations: const []),
      throwsArgumentError,
    );
  });

  test('toGeoJson cierra el anillo en orden [lon, lat]', () {
    final aoi = service.build(
      userLat: _userLat,
      userLon: _userLon,
      stations: [_station('A', 4, 1)],
    );
    final coords =
        (aoi.toGeoJson()['coordinates'] as List).first as List<dynamic>;
    expect(coords.first, coords.last);
    expect((coords.first as List)[0], aoi.ring.first.longitude);
  });

  test('con más de 2 estaciones usa solo las 2 más cercanas', () {
    final aoi = service.build(
      userLat: _userLat,
      userLon: _userLon,
      stations: [
        _station('lejana', 30, 30),
        _station('A', 4, 1),
        _station('B', -2, 5),
      ],
    );
    expect(aoi.stations.map((s) => s.station.id), ['A', 'B']);
    expect(aoi.areaKm2, lessThan(150));
  });
}