
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:multiriskai/screens/stations_map_screen.dart';

void main() {
  testWidgets('StationsMapScreen se construye correctamente',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StationsMapScreen(
          apiKey: 'test',
          sentinelClientId: 'test-client-id',
          sentinelClientSecret: 'test-client-secret',
        ),
      ),
    );

    expect(
      find.text('MultiRiskᴬᴵ — Mapa de estaciones'),
      findsOneWidget,
    );
  });
}
