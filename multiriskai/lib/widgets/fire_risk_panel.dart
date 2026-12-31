/*
Fire Risk Panel
MADE BY KIKI
31 / 12 / 2026
*/

import 'package:flutter/material.dart';

import '../models/geo/geo_models.dart';
import '../models/satellite/spectral_index_models.dart';
import '../models/weather/station_models.dart';
import '../models/weather/weather_observation.dart';
import '../risk/fire/fire_risk_engine.dart';
import '../risk/fire/models/fire_risk_input.dart';
import '../risk/fire/models/fire_risk_result.dart';
import '../services/satellite/sentinel/ndmi_history.dart';
import '../services/satellite/sentinel/sentinel_hub.dart';
import '../services/weather/weather_history_service.dart';
import 'risk_widgets.dart';

class FireRiskPanel extends StatefulWidget {
  const FireRiskPanel({
    super.key,
    required this.weatherHistory,
    required this.sentinel,
    required this.stations,
    required this.latitude,
    required this.longitude,
    required this.selectedIndex,
    this.observation,
    this.rasters,
    this.bounds,
    this.acquiredAtUtc,
  });

  final WeatherHistoryService weatherHistory;
  final SentinelHubService sentinel;
  final List<NearbyStation> stations;
  final double latitude;
  final double longitude;
  final SpectralIndexType selectedIndex;
  final WeatherObservations? observation;
  final Map<SpectralIndexType, SpectralIndexRaster>? rasters;
  final GeoBound? bounds;
  final DateTime? acquiredAtUtc;

  @override
  State<FireRiskPanel> createState() => _FireRiskPanelState();
}

class _FireRiskPanelState extends State<FireRiskPanel> {
  final _engine = FireRiskEngine();

  FireRiskResult? _result;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FireRiskPanel old) {
    super.didUpdateWidget(old);
    if (old.observation != widget.observation ||
        old.rasters != widget.rasters ||
        old.stations.length != widget.stations.length ||
        old.latitude != widget.latitude ||
        old.longitude != widget.longitude) {
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final rasters = widget.rasters;
    final bounds = widget.bounds;
    final acquired = widget.acquiredAtUtc;
    FireRiskResult? result;

    try {
      final weather = await widget.weatherHistory.fetchDailyHistory(
        latitude: widget.latitude,
        longitude: widget.longitude,
        stationId: widget.stations.isEmpty ? null : widget.stations.first.station.id,
      );

      var ndmi = <NdmiHistorySample>[];
      if (rasters != null && bounds != null && acquired != null) {
        try {
          ndmi = await widget.sentinel.fetchNdmiHistory(bounds, acquired);
          debugPrint('[FWI] muestras NDMI: ${ndmi.length}');
        } catch (e) {
          debugPrint('[FWI] NDMI: $e');
        }
      }

      result = _engine.evaluate(FireRiskInput(
        evaluatedAtUtc: DateTime.now().toUtc(),
        latitude: widget.latitude,
        longitude: widget.longitude,
        fwiWeatherHistory: weather,
        spectralRasters: rasters,
        spectralAcquiredAtUtc: acquired,
        ndmiHistory: ndmi,
      ));
    } catch (e) {
      debugPrint('[FWI] ${e.runtimeType}');
    }

    if (!mounted || request != _request) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  Widget get _legend {
    const dry = Color(0xFF823F23);
    const sand = Color(0xFFE1D278);
    return switch (widget.selectedIndex) {
      SpectralIndexType.ndvi => const MapLegend(
          title: 'Vegetación (NDVI)',
          minLabel: 'Poca',
          maxLabel: 'Densa',
          colors: [Color(0xFF78371E), sand, Color(0xFF146428)]),
      SpectralIndexType.ndwi => const MapLegend(
          title: 'Agua (NDWI)',
          minLabel: 'Seco',
          maxLabel: 'Agua',
          colors: [dry, sand, Color(0xFF0A3791)]),
      _ => const MapLegend(
          title: 'Humedad de la vegetación (NDMI)',
          minLabel: 'Seca',
          maxLabel: 'Húmeda',
          colors: [dry, sand, Color(0xFF0F3782)]),
    };
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.observation;
    final wind = o?.windSpeedMetersPerSecond;
    WeatherItem item(IconData i, String l, double? v, String u) => WeatherItem(
        icon: i, label: l, value: v?.toStringAsFixed(1), unit: u);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _legend,
          FireRiskCard(result: _result, loading: _loading),
          const RiskIndicator(
            title: 'Riesgo de inundación',
            icon: Icons.flood,
          ),
          WeatherStrip(items: [
            item(Icons.thermostat, 'Temperatura', o?.temperatureCelsius, '°C'),
            item(Icons.water_drop, 'Humedad', o?.humidityPercent, '%'),
            item(Icons.air, 'Viento', wind == null ? null : wind * 3.6, 'km/h'),
            item(Icons.umbrella, 'Lluvia hoy', o?.precipitationTotalMm, 'mm'),
          ]),
        ],
      ),
    );
  }
}