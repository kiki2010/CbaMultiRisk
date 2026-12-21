/*
Main File 🫩✌️
  File location: ../lib/main.dart
  Date: 16 / 12 / 2026
  
  It’s not as fun as it seems. it’s just settings.
  Made by 'Kiki' 👩‍💻🧙‍♂️
*/

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'config/open_topography_config.dart';

import 'screens/stations_map_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  debugPrint('[OpenTopography] Key configurada: ${OpenTopographyConfig.hasApiKey}');

  final clientId = dotenv.env['SENTINEL_CLIENT_ID'];
  final clientSecret = dotenv.env['SENTINEL_CLIENT_SECRET'];

  if (clientId == null ||
      clientId.isEmpty ||
      clientSecret == null ||
      clientSecret.isEmpty) {
    throw StateError(
      'Faltan las credenciales de Sentinel Hub en el archivo .env',
    );
  }

  runApp(
    MyApp(
      sentinelClientId: clientId,
      sentinelClientSecret: clientSecret,
    ),
  );
}

class MyApp extends StatelessWidget {
  final String sentinelClientId;
  final String sentinelClientSecret;

  const MyApp({
    super.key,
    required this.sentinelClientId,
    required this.sentinelClientSecret,
  });

  static const String _wuApiKey =
      'b6406d53bbee435a806d53bbee735ae1';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MultiRiskAi',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: StationsMapScreen(
        apiKey: _wuApiKey,
        sentinelClientId: sentinelClientId,
        sentinelClientSecret: sentinelClientSecret,
      ),
    );
  }
}
