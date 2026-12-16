// main.dart

import 'package:flutter/material.dart';

import 'screens/stations_map_screen.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static const String _wuApiKey = 'b6406d53bbee435a806d53bbee735ae1';

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MultiRiskAi',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: StationsMapScreen(apiKey: _wuApiKey),
    );
  }
}