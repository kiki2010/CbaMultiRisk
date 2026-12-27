import 'package:flutter_test/flutter_test.dart';
import 'package:multiriskai/services/shared/geo_utils.dart';

void main() {
  const lat0 = -31.4241;
  const lon0 = -64.4978;

  group('projectToPlaneKm', () {
    test('el centro se proyecta en el origen', () {
      final p = GeoUtils.projectToPlaneKm(
        centerLat: lat0, centerLon: lon0, lat: lat0, lon: lon0,
      );
      expect(p.x, closeTo(0, 1e-9));
      expect(p.y, closeTo(0, 1e-9));
    });

    test('norte es +y y este es +x', () {
      final north = GeoUtils.projectToPlaneKm(
        centerLat: lat0, centerLon: lon0, lat: lat0 + 0.1, lon: lon0,
      );
      expect(north.x, closeTo(0, 1e-6));
      expect(north.y, closeTo(11.1195, 0.001));

      final east = GeoUtils.projectToPlaneKm(
        centerLat: lat0, centerLon: lon0, lat: lat0, lon: lon0 + 0.1,
      );
      expect(east.x, closeTo(9.4886, 0.001));
    });

    test('la distancia al origen coincide con haversineKm', () {
      const offsets = [
        [0.03, 0.02],
        [0.15, -0.2],
        [-0.3, 0.4],
        [0.45, 0.45],
      ];
      for (final o in offsets) {
        final lat = lat0 + o[0];
        final lon = lon0 + o[1];
        final p = GeoUtils.projectToPlaneKm(
          centerLat: lat0, centerLon: lon0, lat: lat, lon: lon,
        );
        final planar = (p.x * p.x + p.y * p.y);
        final hav = GeoUtils.haversineKm(lat0, lon0, lat, lon);
        expect(planar, closeTo(hav * hav, 1e-6));
      }
    });
  });

  group('ida y vuelta', () {
    test('unproject(project(p)) devuelve p', () {
      const offsets = [
        [0.03, 0.02],
        [0.15, -0.2],
        [-0.3, 0.4],
      ];
      for (final o in offsets) {
        final lat = lat0 + o[0];
        final lon = lon0 + o[1];
        final p = GeoUtils.projectToPlaneKm(
          centerLat: lat0, centerLon: lon0, lat: lat, lon: lon,
        );
        final back = GeoUtils.unprojectFromPlaneKm(
          centerLat: lat0, centerLon: lon0, x: p.x, y: p.y,
        );
        expect(back.latitude, closeTo(lat, 1e-9));
        expect(back.longitude, closeTo(lon, 1e-9));
      }
    });

    test('funciona cruzando el antimeridiano', () {
      const cLat = -17.0;
      const cLon = 179.9;
      final p = GeoUtils.projectToPlaneKm(
        centerLat: cLat, centerLon: cLon, lat: cLat, lon: -179.9,
      );
      expect(p.x, closeTo(21.27, 0.05)); // 0.2° al este
      final back = GeoUtils.unprojectFromPlaneKm(
        centerLat: cLat, centerLon: cLon, x: p.x, y: p.y,
      );
      expect(back.latitude, closeTo(cLat, 1e-9));
      expect(back.longitude, closeTo(-179.9, 1e-9));
    });
  });

  group('normalizeLongitude', () {
    test('lleva valores a [-180, 180)', () {
      expect(GeoUtils.normalizeLongitude(0), closeTo(0, 1e-12));
      expect(GeoUtils.normalizeLongitude(190), closeTo(-170, 1e-12));
      expect(GeoUtils.normalizeLongitude(-190), closeTo(170, 1e-12));
      expect(GeoUtils.normalizeLongitude(359.5), closeTo(-0.5, 1e-12));
    });
  });

  group('isValidCoordinate', () {
    test('acepta coordenadas válidas', () {
      expect(GeoUtils.isValidCoordinate(lat0, lon0), isTrue);
    });

    test('rechaza nulas, no finitas, fuera de rango y (0, 0)', () {
      expect(GeoUtils.isValidCoordinate(null, lon0), isFalse);
      expect(GeoUtils.isValidCoordinate(lat0, null), isFalse);
      expect(GeoUtils.isValidCoordinate(double.nan, lon0), isFalse);
      expect(GeoUtils.isValidCoordinate(91, lon0), isFalse);
      expect(GeoUtils.isValidCoordinate(lat0, 181), isFalse);
      expect(GeoUtils.isValidCoordinate(0.0, 0.0), isFalse);
    });
  });
}