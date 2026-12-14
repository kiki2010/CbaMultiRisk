import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/station_models.dart';

import '../services/location_service.dart';
import '../services/station_service.dart';

class StationsMapScreen extends StatefulWidget {
  final String apiKey;

  const StationsMapScreen({
    super.key,
    required this.apiKey,
  });

  @override
  State<StationsMapScreen> createState() => _StationsMapScreenState();
}

class _StationsMapScreenState extends State<StationsMapScreen> {
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(

    );
  }
}