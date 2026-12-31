/*
Map + Stations + Satellite + Risk Screen
  File location: ../lib/screens/stations_map_screen.dart
  Date: 31 / 12 / 2026

  Made by 'Kiki' 💻
*/

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:multiriskai/services/satellite/precipitation/gpm_rain_service.dart';
import 'package:path_provider/path_provider.dart';

// Models ¯\(°_o)/¯
import '../models/geo/geo_models.dart';
import '../models/satellite/spectral_index_models.dart';
import '../models/weather/station_models.dart';

// Services ╰(*°▽°*)╯
import '../services/shared/aoi_service.dart';
import '../services/shared/geotiff_decoder.dart';
import '../services/location_service.dart';
import '../services/weather/observation_selector.dart';
import '../services/satellite/terrain/open_topography_service.dart';
import '../services/satellite/satellite_cache_store.dart';
import '../services/shared/secret_redactor.dart';
import '../services/satellite/sentinel/sentinel_hub.dart';
import '../services/weather/station_service.dart';
import '../services/weather/weather_history_service.dart';
import '../services/satellite/terrain/terrain_geotiff_decoder.dart';
import '../services/shared/raster_renderer.dart';

// Widgets ~(￣▽￣)~*
import '../widgets/fire_risk_panel.dart';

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
  static const int _rasterSize = 256;
  static const double _indexOpacityOverTerrain = 0.6;
  static const double _rainOpacityOverLayers = 0.6;

  static const double _minValidAoiFraction = 0.25;
  static const double _goodAoiFraction = 0.90;
  static const List<double> _radiusOptionsKm = [5, 15, 25, 50];

  // Servicios para reutilizar
  final _locationService = LocationService();
  final _mapController = MapController();
  final _aoiService = const AoiService();
  final _geoTiffDecoder = GeoTiffDecoder();
  final _indexRenderer = NdviImageRenderer();
  final _satelliteCache = SatelliteCacheStore();
  final _rainService = GpmRainService();
  final _terrainDecoder = TerrainGeoTiffDecoder();

  late final StationService _stationService;
  late final WeatherHistoryService _weatherHistoryService;
  late final SentinelHubService _sentinelHubService;
  late final OpenTopographyService _openTopographyService;

  // Datos y capas del mapa
  GpmRainLayer? _rain;
  MemoryImage? _rainImage;
  bool _showRain = true;

  TerrainRaster? _terrainRaster;
  MemoryImage? _terrainImage;
  GeoBound? _terrainBounds;
  bool _isLoadingTerrain = false;
  String? _terrainErrorMessage;
  bool _showTerrainOverlay = false;
  bool _terrainHiddenByUser = false;

  String? _activeCacheKey;
  DateTime? _activeAcquisitionDate;
  GeoBound? _activeBounds;
  final Map<SpectralIndexType, MemoryImage> _memoryImages = {};
  Map<SpectralIndexType, SpectralIndexRaster>? _rasters; // para el riesgo

  bool _isLoadingIndex = false;
  String? _indexErrorMessage;
  SpectralIndexType _selectedIndex = SpectralIndexType.ndvi;

  // Datos de ubicación, estaciones y observaciones
  UserLocation? _userLocation;
  List<NearbyStation> _allStations = const [];
  AreaOfInterest? _areaOfInterest;
  StationObservationResult? _weather;

  NearbyStation? get _nearestStation =>
      _allStations.isEmpty ? null : _allStations.first;

  List<NearbyStation> get _selectedStations => _allStations.take(2).toList();

  // Estado Visual y errores generales
  double _selectedRadiusKm = 5;
  bool _isLoading = false;
  String? _errorMessage;
  LocationIssue? _locationIssue;
  bool _showCircles = true;
  bool _showOverlay = true;
  bool _isMapExpanded = false;

  @override
  void initState() {
    super.initState();

    _stationService = StationService(apiKey: widget.apiKey);
    _weatherHistoryService = WeatherHistoryService(apiKey: widget.apiKey);
    _sentinelHubService = SentinelHubService(
      clientId: widget.sentinelClientId,
      clientSecret: widget.sentinelClientSecret,
    );
    _openTopographyService = OpenTopographyService();

    _loadLocationAndStations();
  }

  @override
  void dispose() {
    _stationService.dispose();
    _weatherHistoryService.dispose();
    _sentinelHubService.dispose();
    _mapController.dispose();
    _openTopographyService.dispose();
    _rainService.dispose();
    super.dispose();
  }

  // LOAD LOCATION AND STATIONS YUPIIIIIIII ╰(*°▽°*)╯
  Future<void> _loadLocationAndStations({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _locationIssue = null;
      _indexErrorMessage = null;
      _weather = null;
    });

    try {
      final location = await _locationService.getCurrentLocation();
      if (!mounted) return;

      setState(() => _userLocation = location);

      List<NearbyStation> nearby = const [];

      try {
        nearby = await _stationService.fetchNearbyStations(
          userLat: location.latitude,
          userLon: location.longitude,
          forceRefresh: forceRefresh,
        );
      } on StationException catch (e) {
        debugPrint(
          '[StationsMap] ${e.message} | ${e.technicalDetail ?? ""}',
        );

        if (mounted) {
          setState(() => _errorMessage = e.message);
        }
      }

      if (!mounted) return;
      setState(() => _allStations = nearby);

      final selectedStations = _selectedStations;
      final aoi = _aoiService.build(
        userLat: location.latitude,
        userLon: location.longitude,
        stations: selectedStations,
      );

      if (!mounted) return;
      setState(() => _areaOfInterest = aoi);

      // area of interest ready o((>ω< ))o (‾◡◝)
      await Future.wait<void>([
        _loadWeatherObservation(
          selectedStations,
          forceRefresh: forceRefresh,
        ),
        _loadRainLayer(aoi, location.latitude, location.longitude),
        _loadTerrainLayer(aoi.bounds),
        _loadSatelliteLayer(aoi, forceCatalogCheck: forceRefresh),
      ]);
    } on LocationException catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = e.message;
        _locationIssue = e.issue;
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

  Future<void> _loadWeatherObservation(
    List<NearbyStation> stations, {
    required bool forceRefresh,
  }) async {
    if (stations.isEmpty) {
      if (mounted) {
        setState(() => _weather = null);
      }
      return;
    }

    try {
      final weather = await selectClosestObservation(
        stations: stations,
        fetch: (station) => _stationService.fetchCurrentObservations(
          station: station,
          forceRefresh: forceRefresh,
        ),
      );

      if (!mounted) return;
      setState(() => _weather = weather);

      for (final error in weather.errors) {
        debugPrint('[Weather] Error: ${redactSecrets(error)}');
      }

      debugPrint(
        '[Weather] ${weather.freshness.name} | '
        'station=${weather.station?.station.id} | '
        'fallback=${weather.usedFallback} | '
        'observed=${weather.observation?.observedAtUtc} | '
        'retrieved=${weather.observation?.retrievedAtUtc} | '
        'age=${weather.age?.inMinutes} min',
      );
    } on Exception catch (e) {
      debugPrint('[Weather] Error: ${redactSecrets(e.toString())}');
    }
  }

  Future<void> _loadSatelliteLayer(
    AreaOfInterest aoi, {
    bool forceCatalogCheck = false,
  }) async {
    setState(() {
      _isLoadingIndex = true;
      _indexErrorMessage = null;
    });

    try {
      await _satelliteCache.init();
      final aoiKey = SatelliteCacheStore.buildAoiKey(aoi.bounds);

      if (_satelliteCache.shouldCheckCatalog(
        aoiKey,
        force: forceCatalogCheck,
      )) {
        try {
          final now = DateTime.now().toUtc();
          final acquisitions = await _sentinelHubService.searchAcquisitions(
            bounds: aoi.bounds,
            from: now.subtract(const Duration(days: 30)),
            to: now,
          );

          for (final acquisition in acquisitions) {
            final cacheKey = SatelliteCacheStore.buildCacheKey(
              aoiKey: aoiKey,
              acquisition: acquisition,
              width: _rasterSize,
              height: _rasterSize,
              evalscriptVersion: SentinelHubService.evalscriptVersion,
            );

            var entry = _satelliteCache.getEntry(cacheKey);

            if (entry == null) {
              if ((acquisition.cloudCoverPercent ?? 0) > 70) continue;

              final bytes =
                  await _sentinelHubService.fetchMultiIndexGeoTiffBytes(
                bounds: aoi.bounds,
                acquisitionDateUtc: acquisition.acquisitionDateUtc,
                width: _rasterSize,
                height: _rasterSize,
              );

              final decoded = _geoTiffDecoder.decodeMultiBand(
                bytes: bytes,
                bounds: aoi.bounds,
                acquisitionDate: acquisition.acquisitionDateUtc,
              );

              final isUsable = decoded.isUsable(
                minValidFraction: _minValidAoiFraction,
              );

              entry = SatelliteCacheEntry(
                cacheKey: cacheKey,
                aoiKey: aoiKey,
                acquisitionId: acquisition.id,
                acquisitionDateUtc: acquisition.acquisitionDateUtc,
                cachedAtUtc: DateTime.now().toUtc(),
                width: decoded.width,
                height: decoded.height,
                evalscriptVersion: SentinelHubService.evalscriptVersion,
                validFraction: decoded.validFraction,
                isUsable: isUsable,
                hasGeoTiff: isUsable,
              );

              if (isUsable) {
                await _satelliteCache.saveGeoTiff(entry: entry, bytes: bytes);
              } else {
                await _satelliteCache.recordUnusableScene(entry);
              }
            }

            if (entry.isUsable &&
                entry.hasGeoTiff &&
                entry.validFraction >= _goodAoiFraction) {
              break;
            }
          }

          await _satelliteCache.markCatalogChecked(aoiKey);
        } catch (e) {
          debugPrint('[Satellite] No se pudo actualizar: $e');
        }
      }

      final targetEntry = _satelliteCache.getBestForAoi(
        aoiKey,
        goodFraction: _goodAoiFraction,
      );

      if (targetEntry == null) {
        throw Exception('No hay escenas utilizables para esta zona.');
      }

      debugPrint(
        '[Satellite] Mostrando ${targetEntry.acquisitionDateUtc} | '
        'válidos=${(targetEntry.validFraction * 100).toStringAsFixed(1)}%',
      );

      await _loadImagesForEntry(targetEntry, aoi.bounds);

      // Rasters para el cálculo de riesgo
      final bytes =
          await _satelliteCache.readGeoTiffBytes(targetEntry.cacheKey);
      if (bytes != null && mounted) {
        final decoded = _geoTiffDecoder.decodeMultiBand(
          bytes: bytes,
          bounds: aoi.bounds,
          acquisitionDate: targetEntry.acquisitionDateUtc,
        );
        setState(() => _rasters = Map.from(decoded.rasters));
      }
    } catch (e) {
      if (!mounted) return;

      setState(() => _indexErrorMessage = redactSecrets(e.toString()));
      debugPrint('[SpectralIndex] Error: ${redactSecrets(e.toString())}');
    } finally {
      if (mounted) {
        setState(() => _isLoadingIndex = false);
      }
    }
  }

  Future<void> _loadTerrainLayer(GeoBound bounds) async {
    if (!mounted || _isLoadingTerrain) return;

    setState(() {
      _isLoadingTerrain = true;
      _terrainErrorMessage = null;
    });

    try {
      // Selecciona segun configuración ￣へ￣
      final download = await _openTopographyService.fetchDem(
        bounds: bounds,
      );

      final appDirectory = await getApplicationSupportDirectory();
      final terrainDirectory = Directory('${appDirectory.path}/terrain');
      await terrainDirectory.create(recursive: true);

      final terrainFile = File('${terrainDirectory.path}/terrain_current.tif');
      await terrainFile.writeAsBytes(download.bytes, flush: true);

      final terrainRaster = _terrainDecoder.decode(terrainFile.path);
      final terrainImage = MemoryImage(TerrainRenderer.render(terrainRaster));

      if (!mounted) return;

      setState(() {
        _terrainRaster = terrainRaster;
        _terrainImage = terrainImage;
        _terrainBounds = terrainRaster.bounds;
        _showTerrainOverlay = !_terrainHiddenByUser;
      });

      debugPrint(
        '[Terrain] DEM cargado: '
        '${terrainRaster.width}x${terrainRaster.height} | '
        'mín=${terrainRaster.minElevation.toStringAsFixed(1)} m | '
        'máx=${terrainRaster.maxElevation.toStringAsFixed(1)} m | '
        'media=${terrainRaster.meanElevation.toStringAsFixed(1)} m',
      );
    } catch (e) {
      final message = redactSecrets(e.toString());
      debugPrint('[Terrain] Error: $message');

      if (mounted) {
        setState(() => _terrainErrorMessage = message);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingTerrain = false);
      }
    }
  }

  Future<void> _loadRainLayer(
    AreaOfInterest aoi,
    double lat,
    double lon,
  ) async {
    try {
      final rain = await _rainService.load(
        latitude: lat,
        longitude: lon,
        bounds: aoi.bounds,
      );

      if (!mounted) return;

      setState(() {
        _rain = rain;
        _rainImage = MemoryImage(rain.png);
      });

      debugPrint(
        '[Rain] 24 h | acá=${rain.mmAtUser} mm | '
        'máx zona=${rain.maxMm} mm | fin=${rain.endUtc}',
      );
    } catch (e) {
      debugPrint('[Rain] Error: ${redactSecrets(e.toString())}');
    }
  }

  Future<void> _renderAndCacheAllIndices({
    required String cacheKey,
    required DecodedMultiIndex decoded,
  }) async {
    final stopwatch = Stopwatch()..start();
    final newImages = <SpectralIndexType, MemoryImage>{};

    for (final type in GeoTiffDecoder.bandOrder) {
      final raster = decoded.rasters[type];
      if (raster == null) continue;

      final pngBytes = _indexRenderer.render(raster);

      await _satelliteCache.savePng(
        cacheKey: cacheKey,
        indexType: type,
        paletteVersion: NdviImageRenderer.paletteVersion,
        pngBytes: pngBytes,
      );

      newImages[type] = MemoryImage(pngBytes);
    }

    stopwatch.stop();
    debugPrint(
      '[Satellite] Render 3 PNGs '
      '(v${NdviImageRenderer.paletteVersion}): '
      '${stopwatch.elapsedMilliseconds} ms',
    );

    if (!mounted) return;

    setState(() {
      _activeCacheKey = cacheKey;
      _memoryImages
        ..clear()
        ..addAll(newImages);
    });
  }

  Future<void> _loadImagesForEntry(
    SatelliteCacheEntry entry,
    GeoBound bounds,
  ) async {
    final isAlreadyActive = _activeCacheKey == entry.cacheKey &&
        _memoryImages.length == GeoTiffDecoder.bandOrder.length;

    if (isAlreadyActive) {
      if (!mounted) return;

      setState(() {
        _activeBounds = bounds;
        _activeAcquisitionDate = entry.acquisitionDateUtc;
      });
      return;
    }

    final cachedImages = <SpectralIndexType, MemoryImage>{};
    var needsRegeneration = false;

    for (final type in GeoTiffDecoder.bandOrder) {
      final png = await _satelliteCache.readPngBytes(
        cacheKey: entry.cacheKey,
        indexType: type,
        paletteVersion: NdviImageRenderer.paletteVersion,
      );

      if (png == null) {
        needsRegeneration = true;
        break;
      }

      cachedImages[type] = MemoryImage(png);
    }

    if (needsRegeneration) {
      final geoTiffBytes =
          await _satelliteCache.readGeoTiffBytes(entry.cacheKey);

      if (geoTiffBytes == null) {
        throw Exception('Falta el GeoTIFF original en caché local.');
      }

      debugPrint(
        '[Satellite] Regenerando PNGs desde GeoTIFF '
        '(palette v${NdviImageRenderer.paletteVersion})...',
      );

      final decoded = _geoTiffDecoder.decodeMultiBand(
        bytes: geoTiffBytes,
        bounds: bounds,
        acquisitionDate: entry.acquisitionDateUtc,
      );

      await _renderAndCacheAllIndices(
        cacheKey: entry.cacheKey,
        decoded: decoded,
      );
    } else {
      if (!mounted) return;

      setState(() {
        _activeCacheKey = entry.cacheKey;
        _memoryImages
          ..clear()
          ..addAll(cachedImages);
      });
    }

    if (!mounted) return;

    setState(() {
      _activeBounds = bounds;
      _activeAcquisitionDate = entry.acquisitionDateUtc;
    });
  }

  void _showStationDetails(NearbyStation item) {
    final station = item.station;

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
                  station.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'ID: ${station.id} · '
                  'Distancia: ${item.distanceKm.toStringAsFixed(2)} km',
                ),
                const SizedBox(height: 12),
                Text(
                  'Coordenadas: '
                  '${station.latitude.toStringAsFixed(5)}, '
                  '${station.longitude.toStringAsFixed(5)}',
                ),
                Text('Fuente: ${station.source}'),
                if (station.qcStatus != null)
                  Text('Estado QC: ${station.qcStatus}'),
                if (station.lastUpdateUtc != null)
                  Text(
                    'Última actualización (UTC): '
                    '${station.lastUpdateUtc!.toIso8601String()}',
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
      appBar: _isMapExpanded
          ? null
          : AppBar(
              title: const Text('MultiRisk'),
              actions: [
                IconButton(
                  onPressed: _isLoading || _isLoadingIndex || _isLoadingTerrain
                      ? null
                      : () => _loadLocationAndStations(forceRefresh: true),
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Actualizar',
                ),
              ],
            ),
      body: SafeArea(
        top: _isMapExpanded,
        child: _buildContent(),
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

    final location = _userLocation!;
    final userPoint = LatLng(location.latitude, location.longitude);
    final selectedStations = _selectedStations;
    final activeImage = _memoryImages[_selectedIndex];
    final activeIndexName = _selectedIndex.name.toUpperCase();

    final mapArea = Stack(
      children: [
        _buildMap(
          userPoint: userPoint,
          selectedStations: selectedStations,
          activeImage: activeImage,
        ),
        if (_isLoading || _isLoadingIndex || _isLoadingTerrain)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 3),
          ),
        Positioned(
          top: 10,
          right: 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sideMapButton(
                icon: _isMapExpanded
                    ? Icons.close_fullscreen
                    : Icons.open_in_full,
                tooltip: _isMapExpanded ? 'Contraer mapa' : 'Pantalla completa',
                active: _isMapExpanded,
                onTap: () => setState(() => _isMapExpanded = !_isMapExpanded),
              ),
              const SizedBox(height: 6),
              _sideMapButton(
                icon: Icons.my_location,
                tooltip: 'Centrar en mi ubicación',
                active: false,
                onTap: () => _mapController.move(userPoint, 11.5),
              ),
              const SizedBox(height: 10),
                            _sideMapButton(
                icon: Icons.satellite_alt,
                tooltip: 'Mostrar/ocultar índice satelital',
                active: _showOverlay,
                onTap: () => setState(() => _showOverlay = !_showOverlay),
              ),
              const SizedBox(height: 4),
              Material(
                color: _showOverlay
                    ? const Color(0xFF0B3C49)
                    : const Color(0xE6E8F3F1),
                borderRadius: BorderRadius.circular(10),
                elevation: 2,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    _cycleSpectralIndex();
                    if (!_showOverlay) {
                      setState(() => _showOverlay = true);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      activeIndexName,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _showOverlay
                            ? Colors.white
                            : const Color(0xFF0B3C49),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _sideMapButton(
                icon: Icons.terrain,
                tooltip: 'Relieve',
                active: _showTerrainOverlay,
                onTap: () => setState(() {
                  _showTerrainOverlay = !_showTerrainOverlay;
                  _terrainHiddenByUser = !_showTerrainOverlay;
                }),
              ),
              const SizedBox(height: 6),
              _sideMapButton(
                icon: Icons.water_drop,
                tooltip: 'Lluvia',
                active: _showRain,
                onTap: () => setState(() => _showRain = !_showRain),
              ),
              const SizedBox(height: 6),
              _sideMapButton(
                icon: Icons.adjust,
                tooltip: 'Cobertura de estaciones',
                active: _showCircles,
                onTap: () => setState(() => _showCircles = !_showCircles),
              ),
            ],
          ),
        ),
        if (_indexErrorMessage != null ||
            _terrainErrorMessage != null ||
            _errorMessage != null)
          Positioned(
            left: 10,
            right: 58,
            bottom: 10,
            child: Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  _errorMessage ??
                      _indexErrorMessage ??
                      _terrainErrorMessage!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
      ],
    );

    if (_isMapExpanded) {
      return SizedBox.expand(child: mapArea);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.40,
              child: mapArea,
            ),
          ),
        ),
        Expanded(
          child: FireRiskPanel(
            sentinel: _sentinelHubService,
            weatherHistory: _weatherHistoryService,
            stations: selectedStations,
            latitude: location.latitude,
            longitude: location.longitude,
            selectedIndex: _selectedIndex,
            observation: _weather?.observation,
            rasters: _rasters,
            bounds: _activeBounds,
            acquiredAtUtc: _activeAcquisitionDate,
          ),
        ),
      ],
    );
  }

  void _cycleSpectralIndex() {
    const order = [
      SpectralIndexType.ndvi,
      SpectralIndexType.ndmi,
      SpectralIndexType.ndwi,
    ];
    final next = order[(order.indexOf(_selectedIndex) + 1) % order.length];
    setState(() {
      _selectedIndex = next;
      _indexErrorMessage = null;
    });
    if (!_memoryImages.containsKey(next) && _areaOfInterest != null) {
      _loadSatelliteLayer(_areaOfInterest!);
    }
  }

  Widget _sideMapButton({
    required IconData icon,
    required String tooltip,
    required bool active,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    final bg = active ? const Color(0xFF146C7E) : const Color(0xE6E8F3F1);
    final fg = active ? Colors.white : const Color(0xFF0B3C49);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 20, color: fg),
          ),
        ),
      ),
    );
  }

  Widget _buildMap({
    required LatLng userPoint,
    required List<NearbyStation> selectedStations,
    required MemoryImage? activeImage,
  }) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: userPoint,
        initialZoom: 11.5,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.multiriskai',
        ),
        if (_showTerrainOverlay &&
            _terrainImage != null &&
            _terrainBounds != null)
          OverlayImageLayer(
            key: const ValueKey('terrainLayer'),
            overlayImages: [
              OverlayImage(
                imageProvider: _terrainImage!,
                bounds: LatLngBounds(
                  LatLng(_terrainBounds!.south, _terrainBounds!.west),
                  LatLng(_terrainBounds!.north, _terrainBounds!.east),
                ),
                gaplessPlayback: true,
              ),
            ],
          ),
          if (_showOverlay && activeImage != null && _activeBounds != null)
          OverlayImageLayer(
            key: ValueKey('indexLayer_${_selectedIndex.name}_${_activeCacheKey ?? 'none'}'),
            overlayImages: [
              OverlayImage(
                imageProvider: activeImage,
                bounds: LatLngBounds(
                  LatLng(_activeBounds!.south, _activeBounds!.west),
                  LatLng(_activeBounds!.north, _activeBounds!.east),
                ),
                opacity: _showTerrainOverlay && _terrainImage != null
                    ? _indexOpacityOverTerrain
                    : 1,
                gaplessPlayback: false,
              ),
            ],
          ),
        if (_showRain && _rain != null)
          OverlayImageLayer(
            key: const ValueKey('rainLayer'),
            overlayImages: [
              OverlayImage(
                imageProvider: _rainImage!,
                bounds: LatLngBounds(
                  LatLng(_rain!.south, _rain!.west),
                  LatLng(_rain!.north, _rain!.east),
                ),
                opacity: (_showTerrainOverlay && _terrainImage != null) ||
                        (_showOverlay && activeImage != null)
                    ? _rainOpacityOverLayers
                    : 1,
                filterQuality: FilterQuality.none,
                gaplessPlayback: true,
              ),
            ],
          ),
        if (_showCircles)
          CircleLayer(
            circles: [
              for (final s in selectedStations)
                _buildCoverageCircle(
                  s,
                  isNearest: s.station.id == _nearestStation?.station.id,
                ),
            ],
          ),
        MarkerLayer(
          markers: [
            for (final s in selectedStations) _buildStationMarker(s),
            _buildUserMarker(userPoint),
          ],
        ),
      ],
    );
  }

  Marker _buildUserMarker(LatLng userPoint) {
    return Marker(
      point: userPoint,
      width: 36,
      height: 36,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF146C7E).withAlpha(45),
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: Icon(
            Icons.person_pin_circle,
            color: Color(0xFF0B3C49),
            size: 28,
          ),
        ),
      ),
    );
  }

  Marker _buildStationMarker(NearbyStation item) {
    final station = item.station;
    final isNearest = station.id == _nearestStation?.station.id;

    return Marker(
      point: LatLng(station.latitude, station.longitude),
      width: 24,
      height: 24,
      child: GestureDetector(
        onTap: () => _showStationDetails(item),
        child: Center(
          child: Container(
            width: isNearest ? 14 : 11,
            height: isNearest ? 14 : 11,
            decoration: BoxDecoration(
              color: isNearest
                  ? const Color(0xFF0B3C49)
                  : const Color(0xFF52B7A0),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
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
        ? const Color(0xFF146C7E)
        : const Color(0xFF8FB9A8);

    return CircleMarker(
      point: LatLng(coverage.latitude, coverage.longitude),
      radius: coverage.radiusMeter,
      useRadiusInMeter: true,
      color: color.withAlpha(isNearest ? 45 : 30),
      borderColor: color,
      borderStrokeWidth: isNearest ? 2 : 1.2,
    );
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
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (_locationIssue == LocationIssue.serviceDisabled)
              FilledButton(
                onPressed: () => _locationService.openLocationSettings(),
                child: const Text('Activar GPS'),
              )
            else if (_locationIssue == LocationIssue.permissionDeniedForever)
              FilledButton(
                onPressed: () => _locationService.openAppSettings(),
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