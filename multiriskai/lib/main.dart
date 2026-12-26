/*
Main File 🫩✌️
  File location: ../lib/main.dart
  Date: 26 / 12 / 2026

  It's not as fun as it seems. It's just settings.
  Made by 'Kiki' 👩‍💻🧙‍♂️
*/

import 'package:flutter/material.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'config/api_config.dart';
import 'screens/stations_map_screen.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  debugPrint('OpenTopography    : Set up key ${ApiConfig.hasOpenTopographyApiKey}');
  debugPrint('WeatherUnderground: Set up key ${ApiConfig.hasWeatherUndergroundApiKey}');
  
  if (!ApiConfig.hasSentinelCredentials) {
    throw StateError('The credentials of Sentinel Hub are missing in the .env file');
  }

  runApp(
    MyApp(
      weatherApiKey: ApiConfig.weatherUndergroundApiKey,
      sentinelClientId: ApiConfig.sentinelClientId,
      sentinelClientSecret: ApiConfig.sentinelClientSecret,
    )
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