/*
Main File 🫩✌️
  File location: ../lib/main.dart
  Date: 23 / 12 / 2026

  It's not as fun as it seems. It's just settings.
  Made by 'Kiki' 👩‍💻🧙‍♂️
*/

import 'package:flutter/material.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:archive/archive.dart';

import 'package:multiriskai/services/gpm_api_client.dart';

import 'config/api_config.dart';
import 'screens/stations_map_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  final gpmClient = GpmApiClient();

  debugPrint('GPM TEST --> Iniciando consulta');

  try {
    final now = DateTime.now().toUtc();

    debugPrint('GPM TEST --> Fecha UTC $now');
    debugPrint('[GPM TEST] Enviando solicitud a NASA PPS...');

    final files = await gpmClient.listFiles(year: now.year, month: now.month);
    
    debugPrint('GPM: ${files.length} archivos encontrados');

    for (final period in ['30min', '3hr', '1day']) {
      final file = GpmApiClient.latestOf(files, period);

      debugPrint('[GPM TEST] $period -> ${file?.name ?? 'sin archivos'}');
      debugPrint('[GPM TEST] fin: ${file?.endUtc}');
      debugPrint('[GPM TEST] URL: ${file?.uri}');
    }

    final latest = GpmApiClient.latestOf(files, '30min');

    if (latest != null) {
      final bytes = await gpmClient.downloadFile(latest);
      debugPrint('GPM TEST --> DESCARGANDOOOO ${bytes.length} bytes');

      for (final entry in ZipDecoder().decodeBytes(bytes).files) {
        debugPrint('[GPM TEST] ${entry.name} (${entry.size} bytes)');
      }
    }
  } catch (e, stackTrace) {
    debugPrint('[GPM TEST] ERROR: $e');
    debugPrint('[GPM TEST] $stackTrace');
  } finally {
    gpmClient.close();
    debugPrint('[GPM TEST] Cliente cerrado');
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