/*
Map + Stations + Satellite Screen
  File location: ../lib/screens/stations_map_screen.dart
  Date: 17 / 12 / 2026

  Comments: Added NDWI.
  
  Made by 'Kiki' 💻
*/

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/station_models.dart';
import '../models/geo_models.dart';
import '../models/ndvi_models.dart';
import '../models/weather_observation.dart';

import '../services/location_service.dart';
import '../services/station_service.dart';
import '../services/aoi_service.dart';
import '../services/sentinel_hub.dart';
import '../services/spectral_index_renderer.dart';
import '../services/secret_redactor.dart';
import '../services/station_selector.dart';

class StationsMapScreen extends StatefulWidget {
  final String apiKey;
  final String sentinelClientId;
  final String sentinelClientSecret;

  const StationsMapScreen({
    super.key,
    required this.apiKey,
    required this.sentinelClientId,
    required this.sentinelClientSecret,
  });

  @override
  State<StationsMapScreen> createState() => _StationsMapScreenState();
}

class _StationsMapScreenState extends State<StationsMapScreen> {
  final _locationService = LocationService();
  final _mapController = MapController();

  final _stationSelector = const StationSelector();
  NearbyStation? _selectedWeatherStation;

  WeatherObservations? _weatherObservations;

  late final StationService _stationService;
  late final SentinelHubService _sentinelHubService;

  final _aoiService = const AoiService();
  final _ndviImageRenderer = NdviImageRenderer();

  AreaOfInterest? _areaOfInterest;

  SpectralIndexRaster? _spectralRaster;
  Uint8List? _spectralImageBytes;

  bool _isLoadingIndex = false;
  String? _indexErrorMessage;

  SpectralIndexType _selectedIndex = SpectralIndexType.ndvi;

  static const _radiusOptionsKm = [5.0, 15.0, 25.0, 50.0];
  double _selectedRadiusKm = 5.0;

  bool _isLoading = false;

  UserLocation? _userLocation;

  List<NearbyStation> _allStations = const [];

  List<NearbyStation> get _visibleStations =>
      _allStations
          .where((s) => s.distanceKm <= _selectedRadiusKm)
          .toList();

  NearbyStation? get _nearestStation =>
      _allStations.isEmpty ? null : _allStations.first;

  List<NearbyStation> get _selectedStations =>
      _allStations.take(2).toList();

  String? _errorMessage;
  LocationIssue? _locationIssue;

  bool _showCircles = true;
  bool _showNdvi = true;

  @override
  void initState() {
    super.initState();

    _stationService = StationService(apiKey: widget.apiKey);

    _sentinelHubService = SentinelHubService(
      clientId: widget.sentinelClientId,
      clientSecret: widget.sentinelClientSecret,
    );

    _loadLocationAndStations();
  }

  @override
  void dispose() {
    _sentinelHubService.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadLocationAndStations() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _locationIssue = null;
      _indexErrorMessage = null;
      _spectralRaster = null;
      _spectralImageBytes = null;
      _selectedWeatherStation = null;
    });

    try {
      final location = await _locationService.getCurrentLocation();

      if (!mounted) return;

      setState(() => _userLocation = location);

      final nearby = await _stationService.fetchNearbyStations(
        userLat: location.latitude,
        userLon: location.longitude,
      );

      if (!mounted) return;

      setState(() => _allStations = nearby);

      final selectedStations = _selectedStations;

      final freshestStation = _stationSelector.selectFreshest(
        stations: selectedStations,
      );

      WeatherObservations? observation;

      if (freshestStation != null) {
        try {
          observation = await _stationService.fetchCurrentObservations(
            station: freshestStation,
          );

          if (observation != null) {
            debugPrint('[Weather] Observación recibida correctamente.');
            debugPrint('[Weather] Fecha UTC: ${observation.observedAtUtc}');
            debugPrint('[Weather] Temperatura: ${observation.temperatureCelsius} °C');
            debugPrint('[Weather] Humedad: ${observation.humidityPercent} %');
            debugPrint('[Weather] Viento: ${observation.windSpeedMetersPerSecond} m/s');
            debugPrint('[Weather] Dirección: ${observation.windDirectionDegrees}°');
          } else {
            debugPrint('[Weather] La estación no devolvió observaciones.');
          }
        } catch (e) {
          debugPrint('[Weather] Error consultando observaciones: $e');
        }
      }

      setState(() {
        _selectedWeatherStation = freshestStation;
        _weatherObservations = observation;
      });

      if (freshestStation != null) {
        debugPrint(
          '[Weather] Estación seleccionada: '
          '${freshestStation.station.name} '
          '(ID: ${freshestStation.station.id})',
        );
      } else {
        debugPrint(
          '[Weather] Ninguna de las dos estaciones tiene '
          'una actualización válida dentro de los últimos 30 minutos.',
        );
      }

      final aoi = _aoiService.build(
        userLat: location.latitude,
        userLon: location.longitude,
        stations: selectedStations,
      );

      if (!mounted) return;

      setState(() => _areaOfInterest = aoi);

      await _loadSelectedIndex(aoi);
    } on LocationException catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = e.message;
        _locationIssue = e.issue;
        _allStations = const [];
      });
    } on StationException catch (e) {
      if (!mounted) return;

      debugPrint(
        '[StationsMap] ${e.message} | ${e.technicalDetail ?? ""}',
      );

      setState(() {
        _errorMessage = e.message;
        _allStations = const [];
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Error inesperado: ${redactSecrets(e.toString())}';
        _allStations = const [];
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadSelectedIndex(AreaOfInterest aoi) async {
    setState(() {
      _isLoadingIndex = true;
      _indexErrorMessage = null;
    });

    try {
      final now = DateTime.now().toUtc();
      final from = now.subtract(const Duration(days: 30));

      final SpectralIndexRaster raster;

      switch (_selectedIndex) {
        case SpectralIndexType.ndvi:
          raster = await _sentinelHubService.getNdvi(
            aoi: aoi,
            from: from,
            to: now,
          );
          break;

        case SpectralIndexType.ndmi:
          raster = await _sentinelHubService.getNdmi(
            aoi: aoi,
            from: from,
            to: now,
          );
          break;
        
        case SpectralIndexType.ndwi:
          raster = await _sentinelHubService.getNdwi(
            aoi: aoi,
            from: from,
            to: now,
          );
          break;

        default:
          throw UnsupportedError(
            'El índice ${_selectedIndex.name.toUpperCase()} '
            'todavía no está implementado.',
          );
      }

      final imageBytes = _ndviImageRenderer.render(raster);

      if (!mounted) return;

      setState(() {
        _spectralRaster = raster;
        _spectralImageBytes = imageBytes;
      });

      debugPrint(
        '[${_selectedIndex.name.toUpperCase()}] Raster recibido: '
        '${raster.width}x${raster.height} | '
        'Mínimo: ${raster.minimum} | '
        'Máximo: ${raster.maximum} | '
        'Promedio: ${raster.mean}',
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _indexErrorMessage = e.toString();
      });

      debugPrint('[SpectralIndex] Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingIndex = false;
        });
      }
    }
  }

  void _showStationDetails(NearbyStation item) {
    final s = item.station;

    showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'ID: ${s.id} · Distancia: '
                  '${item.distanceKm.toStringAsFixed(2)} km',
                ),
                const SizedBox(height: 12),
                Text(
                  'Coordenadas: '
                  '${s.latitude.toStringAsFixed(5)}, '
                  '${s.longitude.toStringAsFixed(5)}',
                ),
                Text('Fuente: ${s.source}'),
                if (s.qcStatus != null)
                  Text('Estado QC: ${s.qcStatus}'),
                if (s.lastUpdateUtc != null)
                  Text(
                    'Última actualización (UTC): '
                    '${s.lastUpdateUtc!.toIso8601String()}',
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MultiRiskᴬᴵ — Mapa de estaciones'),
        actions: [
          IconButton(
            onPressed: _isLoading || _isLoadingIndex
                ? null
                : _loadLocationAndStations,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildRadiusBar(),
          _buildIndexSelector(),
          Expanded(
            child: _buildContent(),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'toggleSpectralIndex',
            mini: true,
            onPressed: _spectralRaster == null
                ? null
                : () {
                    setState(() {
                      _showNdvi = !_showNdvi;
                    });
                  },
            tooltip: _showNdvi
                ? 'Ocultar ${_selectedIndex.name.toUpperCase()}'
                : 'Mostrar ${_selectedIndex.name.toUpperCase()}',
            child: Icon(
              _showNdvi ? Icons.layers : Icons.layers_outlined,
            ),
          ),

          const SizedBox(height: 12,),

          FloatingActionButton.small(
            heroTag: 'toggleCircles',
            onPressed: () {
              setState(() {
                _showCircles = !_showCircles;
              });
            },
            tooltip: _showCircles
              ? 'Ocultar círculos'
              : 'Mostrar Círculos',
            child: Icon(
              _showCircles
                ? Icons.visibility_off
                : Icons.visibility,
            ),
          ),

          const SizedBox(height: 12,),
          if (_userLocation != null)
            FloatingActionButton(
              heroTag: 'mylocation',
              onPressed: () {
                _mapController.move(
                  LatLng(
                    _userLocation!.latitude,
                    _userLocation!.longitude,
                  ),
                  11.5
                );
              },
              tooltip: 'Centrar en mi ubicación',
              child: const Icon(Icons.my_location),
            ),
        ],
      ),
    );
  }

  Widget _buildRadiusBar() {
    return Material(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        child: Row(
          children: [
            const Text('Radio: '),
            const SizedBox(width: 4),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _radiusOptionsKm.map((km) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${km.toInt()} km'),
                        selected: _selectedRadiusKm == km,
                        onSelected: (selected) {
                          if (!selected || _selectedRadiusKm == km) {
                            return;
                          }

                          setState(() => _selectedRadiusKm = km);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIndexSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8
      ),
      child: SegmentedButton<SpectralIndexType>(
        segments: const [
          ButtonSegment<SpectralIndexType>(
            value: SpectralIndexType.ndvi,
            label: Text('NDVI'),
            icon: Icon(Icons.eco),
          ),

          ButtonSegment<SpectralIndexType>(
            value: SpectralIndexType.ndmi,
            label: Text('NDMI'),
            icon: Icon(Icons.water_drop)
          ),

          ButtonSegment<SpectralIndexType>(
            value: SpectralIndexType.ndwi,
            label: Text('NDWI'),
            icon: Icon(Icons.water)
          ),
        ],
        selected: {_selectedIndex},
        onSelectionChanged: (selection) {
          final index = selection.first;

          if (index == _selectedIndex || _isLoadingIndex) {
            return;
          }

          setState(() {
            _selectedIndex = index;
            _spectralRaster = null;
            _spectralImageBytes = null;
            _indexErrorMessage = null;
          });

          final aoi = _areaOfInterest;

          if (aoi != null) {
            _loadSelectedIndex(aoi);
          }
        },
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading && _userLocation == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Obteniendo ubicación y estaciones cercanas...'),
          ],
        ),
      );
    }

    if (_userLocation == null && _errorMessage != null) {
      return _buildFullError();
    }

    final userPoint = LatLng(
      _userLocation!.latitude,
      _userLocation!.longitude,
    );

    final selectedStations = _selectedStations;

    final selectedIds = {
      for (final s in selectedStations) s.station.id,
    };

    final otherVisibleStations = _visibleStations.where(
      (s) => !selectedIds.contains(s.station.id),
    );

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: userPoint,
            initialZoom: 11.5,
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.multiriskai',
            ),

            if (_showNdvi &&
              _spectralRaster != null &&
              _spectralImageBytes != null)
            OverlayImageLayer(
              overlayImages: [
                OverlayImage(
                  imageProvider: MemoryImage(_spectralImageBytes!),
                  bounds: LatLngBounds(
                    LatLng(
                      _spectralRaster!.bounds.south,
                      _spectralRaster!.bounds.west,
                    ),
                    LatLng(
                      _spectralRaster!.bounds.north,
                      _spectralRaster!.bounds.east,
                    ),
                  ),
                  opacity: 0.90,
                  gaplessPlayback: true,
                ),
              ],
            ),

            if (_showCircles)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: userPoint,
                    radius: _selectedRadiusKm * 1000,
                    useRadiusInMeter: true,
                    color: Colors.teal.withAlpha(30),
                    borderColor: Colors.teal,
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            
            if (_showCircles)
              CircleLayer(
                circles: [
                  for (var i = 0; i < selectedStations.length; i++)
                    _buildCoverageCircle(
                      selectedStations[i],
                      isNearest: identical(
                        selectedStations[i],
                        _nearestStation,
                      ),
                    ),
                ],
              ),

            MarkerLayer(
              markers: [
                Marker(
                  point: userPoint,
                  width: 40,
                  height: 40,
                  child: const Icon(
                    Icons.person_pin_circle,
                    color: Colors.blue,
                    size: 40,
                  ),
                ),

                ...otherVisibleStations.map(
                  (item) => _buildStationMarker(
                    item,
                    isSelected: false,
                  ),
                ),

                ..._selectedStations.map(
                  (item) => _buildStationMarker(
                    item,
                    isSelected: true,
                  ),
                ),
              ],
            ),
          ],
        ),

        if (_isLoading || _isLoadingIndex)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),

        if (_isLoadingIndex)
          const Positioned(
            top: 12,
            right: 12,
            child: Chip(
              avatar: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              ),
              label: Text('Cargando NDVI'),
            ),
          )
        else if (_spectralRaster != null && _showNdvi)
          const Positioned(
            top: 12,
            right: 12,
            child: Chip(
              avatar: Icon(
                Icons.satellite_alt,
                size: 18,
              ),
              label: Text('NDVI activo'),
            ),
          ),

        if (_indexErrorMessage != null)
          Positioned(
            left: 12,
            right: 12,
            top: 60,
            child: Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Error al obtener NDVI:\n$_indexErrorMessage',
                  style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onErrorContainer,
                  ),
                ),
              ),
            ),
          ),

        if (_errorMessage != null ||
            (!_isLoading && _visibleStations.isEmpty))
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _errorMessage ?? _emptyMessage(),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          Positioned(
            left: 12,
            top: 12,
            child: Chip(
              label: Text(
                '${_visibleStations.length} estaciones '
                'en ${_selectedRadiusKm.toInt()} km',
              ),
            ),
          ),
      ],
    );
  }

  Marker _buildStationMarker(
    NearbyStation item, {
    required bool isSelected,
  }) {
    final s = item.station;

    return Marker(
      point: LatLng(s.latitude, s.longitude),
      width: isSelected ? 52 : 44,
      height: isSelected ? 52 : 44,
      child: GestureDetector(
        onTap: () => _showStationDetails(item),
        child: Icon(
          isSelected ? Icons.pin_drop : Icons.location_on,
          color: isSelected ? Colors.deepOrange : Colors.red,
          size: isSelected ? 46 : 38,
        ),
      ),
    );
  }

  CircleMarker _buildCoverageCircle(
    NearbyStation item, {
    required bool isNearest,
  }) {
    final coverage = CoverageCircle.fromStation(item.station);

    final color = isNearest
        ? Colors.deepOrange
        : Colors.orange;

    return CircleMarker(
      point: LatLng(
        coverage.latitude,
        coverage.longitude,
      ),
      radius: coverage.radiusMeter,
      useRadiusInMeter: true,
      color: color.withAlpha(isNearest ? 70 : 40),
      borderColor: color,
      borderStrokeWidth: isNearest ? 3 : 1.5,
    );
  }

  String _emptyMessage() {
    final nearest = _nearestStation;

    if (nearest == null) {
      return 'No hay estaciones cerca de ti';
    }

    return 'No hay estaciones dentro de '
        '${_selectedRadiusKm.toInt()} km. '
        'La más cercana está a '
        '${nearest.distanceKm.toStringAsFixed(1)} km. '
        'Probá ampliar el radio.';
  }

  Widget _buildFullError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_off, size: 48),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (_locationIssue == LocationIssue.serviceDisabled)
              FilledButton(
                onPressed: () =>
                    _locationService.openLocationSettings(),
                child: const Text('Activar GPS'),
              )
            else if (_locationIssue ==
                LocationIssue.permissionDeniedForever)
              FilledButton(
                onPressed: () =>
                    _locationService.openAppSettings(),
                child: const Text('Abrir ajustes de la app'),
              )
            else
              FilledButton(
                onPressed: _loadLocationAndStations,
                child: const Text('Reintentar'),
              ),
          ],
        ),
      ),
    );
  }
}
