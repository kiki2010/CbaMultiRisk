import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiriskai/models/geo_models.dart';
import 'package:multiriskai/services/open_topography_service.dart';

void main() {
  test('descarga un DTM ANADEM real', () async {
    dotenv.loadFromString(envString: File('.env').readAsStringSync());
    final service = OpenTopographyService();
    addTearDown(service.dispose);

    final result = await service.fetchDem(
      bounds: const GeoBound(
        south: -31.43,
        north: -31.40,
        west: -64.52,
        east: -64.49,
      ),
    );

    final file = File('build/anadem_test.tif');
    await file.create(recursive: true);
    await file.writeAsBytes(result.bytes);

    print('Descargados ${result.bytes.length} bytes en ${file.path}');
  });
}