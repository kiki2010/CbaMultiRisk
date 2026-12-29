/*
Map + Stations + Satellite Screen
  File location: ../lib/screens/stations_map_screen.dart
  Date: 26 / 12 / 2026

  Made by 'Kiki' 💻
*/
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:multiriskai/services/satellite/precipitation/gpm_rain_service.dart';
import 'package:path_provider/path_provider.dart';

import '../models/geo/geo_models.dart';
import '../models/satellite/spectral_index_models.dart';
import '../models/weather/station_models.dart';
import '../services/shared/aoi_service.dart';
import '../services/shared/geotiff_decoder.dart';
import '../services/location_service.dart';
import '../services/weather/observation_selector.dart';
import '../services/satellite/terrain/open_topography_service.dart';
import '../services/satellite/satellite_cache_store.dart';
import '../services/shared/secret_redactor.dart';
import '../services/satellite/sentinel/sentinel_hub.dart';
import '../services/satellite/sentinel/spectral_index_renderer.dart';
import '../services/weather/station_service.dart';
import '../services/satellite/terrain/terrain_geotiff_decoder.dart';
import '../services/satellite/terrain/terrain_renderer.dart';

// Fire Risk (。﹏。*)
import '../risk/fire/models/fire_risk_result.dart';

// Widgets ~(￣▽￣)~*
import '../widgets/layers_sheet.dart';
import '../widgets/map_legend.dart';
import '../widgets/risk_indicator.dart';
import '../widgets/weather_strip.dart';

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

  bool _isLoadingIndex = false;
  String? _indexErrorMessage;
  SpectralIndexType _selectedIndex = SpectralIndexType.ndvi;

  // Datos de ubicación, estaciones y observaciones
  UserLocation? _userLocation;
  List<NearbyStation> _allStations = const [];
  AreaOfInterest? _areaOfInterest;
  StationObservationResult? _weather;

  NearbyStation? get _nearestStation => _allStations.isEmpty ? null : _allStations.first;

  List<NearbyStation> get _selectedStations => _allStations.take(2).toList();

  // Estado Visual y errores generales
  double _selectedRadiusKm = 5;
  bool _isLoading = false;
  String? _errorMessage;
  LocationIssue? _locationIssue;
  bool _showCircles = true;
  bool _showOverlay = true;

  @override
  void initState() {
    super.initState();

    _stationService = StationService(apiKey: widget.apiKey);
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

      final nearby = await _stationService.fetchNearbyStations(
        userLat: location.latitude,
        userLon: location.longitude,
        forceRefresh: forceRefresh,
      );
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

  Future<void> _loadWeatherObservation(
    List<NearbyStation> stations, {
    required bool forceRefresh,
  }) async {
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
                await _satelliteCache.saveGeoTiff(
                  entry: entry,
                  bytes: bytes,
                );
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

  Future<void> _loadTerrainLayer(GeoBound bounds) async {
    if (!mounted || _isLoadingTerrain) return;

    setState(() {
      _isLoadingTerrain = true;
      _terrainErrorMessage = null;
    });

    try {
      final download = await _openTopographyService.fetchDem(
        bounds: bounds,
        dataSet: TerrainDataSet.anadem,
      );

      final appDirectory = await getApplicationSupportDirectory();
      final terrainDirectory = Directory('${appDirectory.path}/terrain');
      await terrainDirectory.create(recursive: true);

      final terrainFile = File(
        '${terrainDirectory.path}/terrain_current.tif',
      );
      await terrainFile.writeAsBytes(download.bytes, flush: true);

      final terrainRaster = _terrainDecoder.decode(terrainFile.path);
      final terrainImage = MemoryImage(
        TerrainRenderer.render(terrainRaster),
      );

      if (!mounted) return;

      setState(() {
        _terrainRaster = terrainRaster;
        _terrainImage = terrainImage;
        _terrainBounds = terrainRaster.bounds;
        _showTerrainOverlay = !_terrainHiddenByUser;
      });

      debugPrint(
        '[Terrain] DTM cargado: '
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
      debugPrint('[Rain] Error: $e');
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
    final isAlreadyActive =
        _activeCacheKey == entry.cacheKey &&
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
    final hasActiveImage = _memoryImages[_selectedIndex] != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Estaciones + satelites'),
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
            onPressed: !hasActiveImage
                ? null
                : () => setState(() => _showOverlay = !_showOverlay),
            tooltip: _showOverlay
                ? 'Ocultar ${_selectedIndex.name.toUpperCase()}'
                : 'Mostrar ${_selectedIndex.name.toUpperCase()}',
            child: Icon(
              _showOverlay ? Icons.layers : Icons.layers_outlined,
            ),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.small(
            heroTag: 'toggleCircles',
            onPressed: () => setState(() => _showCircles = !_showCircles),
            tooltip: _showCircles ? 'Ocultar círculos' : 'Mostrar círculos',
            child: Icon(
              _showCircles ? Icons.visibility_off : Icons.visibility,
            ),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.small(
            heroTag: 'toggleTerrain',
            onPressed: _terrainImage == null
                ? null
                : () => setState(() {
                      _showTerrainOverlay = !_showTerrainOverlay;
                      _terrainHiddenByUser = !_showTerrainOverlay;
                    }),
            tooltip: _showTerrainOverlay
                ? 'Ocultar Relieve'
                : 'Mostrar Relieve',
            child: Icon(
              _showTerrainOverlay
                  ? Icons.terrain
                  : Icons.terrain_outlined,
            ),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.small(
            heroTag: 'toggleRain',
            onPressed: _rain == null
                ? null
                : () => setState(() => _showRain = !_showRain),
            tooltip: 'Lluvia 24 h: ${_rain?.mmAtUser ?? "-"} mm',
            child: Icon(
              _showRain ? Icons.umbrella : Icons.umbrella_outlined,
            ),
          ),
          const SizedBox(height: 12),
          if (_userLocation != null)
            FloatingActionButton(
              heroTag: 'mylocation',
              onPressed: () {
                _mapController.move(
                  LatLng(
                    _userLocation!.latitude,
                    _userLocation!.longitude,
                  ),
                  11.5,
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                          if (!selected || _selectedRadiusKm == km) return;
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

  // Cambia el índice mostrado; solo vuelve a cargar Sentinel si falta en memoria.
  Widget _buildIndexSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
            icon: Icon(Icons.water_drop),
          ),
          ButtonSegment<SpectralIndexType>(
            value: SpectralIndexType.ndwi,
            label: Text('NDWI'),
            icon: Icon(Icons.water),
          ),
        ],
        selected: {_selectedIndex},
        onSelectionChanged: (selection) {
          final index = selection.first;
          if (index == _selectedIndex) return;

          setState(() {
            _selectedIndex = index;
            _indexErrorMessage = null;
          });

          if (!_memoryImages.containsKey(index) && _areaOfInterest != null) {
            _loadSatelliteLayer(_areaOfInterest!);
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

    final visibleStations = _allStations
        .where((station) => station.distanceKm <= _selectedRadiusKm)
        .toList();

    final selectedStations = _selectedStations;
    final selectedIds = {
      for (final station in selectedStations) station.station.id,
    };

    final otherVisibleStations = visibleStations.where(
      (station) => !selectedIds.contains(station.station.id),
    );

    final activeImage = _memoryImages[_selectedIndex];
    final activeIndexName = _selectedIndex.name.toUpperCase();

    return Stack(
      children: [
        _buildMap(
          userPoint: userPoint,
          visibleStations: visibleStations,
          selectedStations: selectedStations,
          otherVisibleStations: otherVisibleStations,
          activeImage: activeImage,
        ),

        if (_isLoading || _isLoadingIndex)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),

        if (_isLoadingIndex)
          Positioned(
            top: 12,
            right: 12,
            child: Chip(
              avatar: const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              label: Text('Cargando $activeIndexName'),
            ),
          )
        else if (activeImage != null && _showOverlay)
          Positioned(
            top: 12,
            right: 12,
            child: Chip(
              avatar: const Icon(Icons.satellite_alt, size: 18),
              label: Text(
                _activeAcquisitionDate == null
                    ? '$activeIndexName activo'
                    : '$activeIndexName · '
                        '${_activeAcquisitionDate!.day}/'
                        '${_activeAcquisitionDate!.month}',
              ),
            ),
          ),

          Positioned(
          left: 12,
          right: 12,
          top: 60,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (_isLoadingTerrain)
                const Chip(label: Text('Cargando relieve...'))
              else if (_showTerrainOverlay && _terrainRaster != null)
                Chip(
                  label: Text(
                    'Relieve: ${_terrainRaster!.minElevation.round()}–'
                    '${_terrainRaster!.maxElevation.round()} m',
                  ),
                ),
              if (_indexErrorMessage != null)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Error al obtener $activeIndexName:\n'
                      '$_indexErrorMessage',
                    ),
                  ),
                ),
              if (_terrainErrorMessage != null)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    title: const Text('Error al obtener el relieve'),
                    subtitle: Text(
                      redactSecrets(_terrainErrorMessage!),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: TextButton(
                      onPressed: _areaOfInterest == null
                          ? null
                          : () => _loadTerrainLayer(_areaOfInterest!.bounds),
                      child: const Text('Reintentar'),
                    ),
                  ),
                ),
            ],
          ),
        ),

        if (_errorMessage != null ||
            (!_isLoading && visibleStations.isEmpty))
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
                '${visibleStations.length} estaciones '
                'en ${_selectedRadiusKm.toInt()} km',
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMap({
    required LatLng userPoint,
    required List<NearbyStation> visibleStations,
    required List<NearbyStation> selectedStations,
    required Iterable<NearbyStation> otherVisibleStations,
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
            key: const ValueKey('indexLayer'),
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
                gaplessPlayback: true,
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
      ],
    );
  }
  
  Marker _buildStationMarker(
    NearbyStation item, {
    required bool isSelected,
  }) {
    final station = item.station;

    return Marker(
      point: LatLng(station.latitude, station.longitude),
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
    final color = isNearest ? Colors.deepOrange : Colors.orange;

    return CircleMarker(
      point: LatLng(coverage.latitude, coverage.longitude),
      radius: coverage.radiusMeter,
      useRadiusInMeter: true,
      color: color.withAlpha(isNearest ? 70 : 40),
      borderColor: color,
      borderStrokeWidth: isNearest ? 3 : 1.5,
    );
  }

  String _emptyMessage() {
    final nearestStation = _nearestStation;

    if (nearestStation == null) {
      return 'No hay estaciones cerca de ti';
    }

    return 'No hay estaciones dentro de '
        '${_selectedRadiusKm.toInt()} km. '
        'La más cercana está a '
        '${nearestStation.distanceKm.toStringAsFixed(1)} km. '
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
                onPressed: () => _locationService.openLocationSettings(),
                child: const Text('Activar GPS'),
              )
            else if (_locationIssue ==
                LocationIssue.permissionDeniedForever)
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