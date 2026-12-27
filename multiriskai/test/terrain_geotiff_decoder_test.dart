
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiriskai/services/satellite/terrain/terrain_geotiff_decoder.dart';

void main() {
  test('Decodifica el GeoTIFF ANADEM', () {
    final file = File('build/anadem_test.tif');

    expect(file.existsSync(), isTrue);

    final decoder = TerrainGeoTiffDecoder();
    final terrain = decoder.decode(file.path);

    print('\n========== ANADEM ==========');
    print('Dimensiones: ${terrain.width} x ${terrain.height}');
    print('Píxeles válidos: ${terrain.validPixelCount}');
    print('NoData: ${terrain.noDataValue}');
    print('Mínimo: ${terrain.minElevation} m');
    print('Máximo: ${terrain.maxElevation} m');
    print('Promedio: ${terrain.meanElevation} m');
    print('============================\n');


    print('EPSG: ${terrain.geoInfo.srid}');
    print('Resolución X: ${terrain.geoInfo.xRes}');
    print('Resolución Y: ${terrain.geoInfo.yRes}');
    print('Bounds:');
    print('  Oeste: ${terrain.bounds.west}');
    print('  Este: ${terrain.bounds.east}');
    print('  Sur: ${terrain.bounds.south}');
    print('  Norte: ${terrain.bounds.north}');
    print('Resolución horizontal: ${terrain.pixelWidthMeters} m');
    print('Resolución vertical: ${terrain.pixelHeightMeters} m');

    expect(terrain.width, 111);
    expect(terrain.height, 111);
    expect(terrain.validPixelCount, greaterThan(0));
    expect(terrain.minElevation, lessThan(terrain.maxElevation));
  });
}
