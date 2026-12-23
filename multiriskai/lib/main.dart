/*
Main File 🫩✌️
  File location: ../lib/main.dart
  Date: 22 / 12 / 2026

  It's not as fun as it seems. It's just settings.
  Made by 'Kiki' 👩‍💻🧙‍♂️
*/

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:multiriskai/services/gpm_api_client.dart';

import 'config/api_config.dart';
import 'screens/stations_map_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  final gpmClient = GpmApiClient();

  try {
    final now = DateTime.now().toUtc();

    final files = await gpmClient.listFiles(year: now.year, month: now.month);
    
    debugPrint('GPM: ${files.length} archivos encontrados');

    for (final file in files.take(10)) {
      debugPrint(file.toString());
      debugPrint('URL: ${file.uri}');
    }
  } catch (e) {
    debugPrint('Error GPM: $e');
  } finally {
    gpmClient.close();
  }

  debugPrint(
    '[OpenTopography] Key configurada: ${ApiConfig.hasOpenTopographyApiKey}',
  );
  debugPrint(
    '[WeatherUnderground] Key configurada: '
    '${ApiConfig.hasWeatherUndergroundApiKey}',
  );

  if (!ApiConfig.hasSentinelCredentials) {
    throw StateError(
      'Faltan las credenciales de Sentinel Hub en el archivo .env',
    );
  }

  runApp(
    MyApp(
      weatherApiKey: ApiConfig.weatherUndergroundApiKey,
      sentinelClientId: ApiConfig.sentinelClientId,
      sentinelClientSecret: ApiConfig.sentinelClientSecret,
    ),
  );
}

class MyApp extends StatelessWidget {
  final String weatherApiKey;
  final String sentinelClientId;
  final String sentinelClientSecret;

  const MyApp({
    super.key,
    required this.weatherApiKey,
    required this.sentinelClientId,
    required this.sentinelClientSecret,
  });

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
        apiKey: weatherApiKey,
        sentinelClientId: sentinelClientId,
        sentinelClientSecret: sentinelClientSecret,
      ),
    );
  }
}   