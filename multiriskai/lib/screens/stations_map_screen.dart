/*
Map + Stations + Satellite Screen
  File location: ../lib/screens/stations_map_screen.dart
  Date: 24 / 12 / 2026
  Comments: intentando arreglar problema de nvdi
  Made by 'Kiki' 💻
*/
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:multiriskai/services/gpm_rain_service.dart';
import 'package:path_provider/path_provider.dart';

import '../models/geo_models.dart';
import '../models/ndvi_models.dart';
import '../models/station_models.dart';
import '../services/aoi_service.dart';
import '../services/geotiff_decoder.dart';
import '../services/location_service.dart';
import '../services/satellite_cache_store.dart';
import '../services/secret_redactor.dart';
import '../services/sentinel_hub.dart';
import '../services/spectral_index_renderer.dart';
import '../services/station_service.dart';
import '../services/open_topography_service.dart';
import '../services/terrain_geotiff_decoder.dart';
import '../services/terrain_renderer.dart';
import '../services/observation_selector.dart';
import '../services/smap_soil_moisture_service.dart';
import '../models/smap_models.dart';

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
  static const double _minValidAoiFraction = 0.25;
  static const double _goodAoiFraction = 0.90;

  final _locationService = LocationService();
  final _mapController = MapController();
  final _aoiService = const AoiService();
  final _geoTiffDecoder = GeoTiffDecoder();
  final _indexRenderer = NdviImageRenderer();
  final _satelliteCache = SatelliteCacheStore();

  final _smapService = SmapSoilMoistureService();
  bool _isTestingSmap = false;

  List<SmapRaster> _smapSurface = [];
  List<SmapRaster> _smapRootzone = [];

  bool _isLoadingSmap = false;
  String? _smapErrorMessage;

  final _rainService = GpmRainService();
  GpmRainLayer? _rain;
  MemoryImage? _rainImage;
  bool _showRain = true;

  late final StationService _stationService;
  late final SentinelHubService _sentinelHubService;

  final _terrainDecoder = TerrainGeoTiffDecoder();
  TerrainRaster? _terrainRaster;

  late final OpenTopographyService _openTopographyService;

  MemoryImage? _terrainImage;
  GeoBound? _terrainBounds;

  bool _isLoadingTerrain = false;
  String? _terrainErrorMessage;
  bool _showTerrainOverlay = false;

  StationObservationResult? _weather;

  AreaOfInterest? _areaOfInterest;

  String? _activeCacheKey;
  DateTime? _activeAcquisitionDate;
  GeoBound? _activeBounds;
  final Map<SpectralIndexType, MemoryImage> _memoryImages = {};

  bool _isLoadingIndex = false;
  String? _indexErrorMessage;

  SpectralIndexType _selectedIndex = SpectralIndexType.ndvi;

  static const _radiusOptionsKm = [5.0, 15.0, 25.0, 50.0];
  double _selectedRadiusKm = 5.0;

  bool _isLoading = false;

  UserLocation? _userLocation;
  List<NearbyStation> _allStations = const [];

  NearbyStation? get _nearestStation =>
      _allStations.isEmpty ? null : _allStations.first;

  List<NearbyStation> get _selectedStations => _allStations.take(2).toList();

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
    _smapService.dispose();
    super.dispose();
  }

  Future<void> _testSmap() async {
    if (_isTestingSmap) return;

    setState(() {
      _isTestingSmap = true;
    });

    try {
      await _smapService.testNasaConnection();
      debugPrint('[SMAP] Prueba finalizada.');
    } catch (e, stackTrace) {
      debugPrint('[SMAP] ERROR: $e');
      debugPrint('$stackTrace');
    } finally {
      if (mounted) {
        setState(() => _isTestingSmap = false);
      }
    }
  }
  
  Future<void> _loadSmapLayer(GeoBound bounds) async {
    if (_isLoadingSmap) return;

    setState(() {
      _isLoadingSmap = true;
      _smapErrorMessage = null;
    });

    try {
      debugPrint('[SMAP] Iniciando carga de ambas variables...');

      final result = await _smapService.loadBoth(
        bounds: bounds,
      );

      if (!mounted) return;

      setState(() {
        _smapSurface = result.surface;
        _smapRootzone = result.rootzone;
      });

      debugPrint(
        '[SMAP] Superficie: ${result.surface.length} rasters | '
        'Raíz: ${result.rootzone.length} rasters',
      );

      for (final raster in result.surface) {
        debugPrint(
          '[SMAP] Superficie ${raster.granuleId}: '
          '${raster.validPixels.length} píxeles válidos',
        );
      }

      debugPrint('[SMAP] Decodificación y guardado finalizados.');

      debugPrint(
        '[SMAP] Raíz: ${result.rootzone.length} rasters | '
        'Píxeles válidos totales: '
        '${result.rootzone.fold<int>(
          0,
          (total, raster) => total + raster.validPixels.length,
        )}',
      );

      debugPrint('[SMAP] Saliendo de _loadSmapLayer().');
    } catch (e, stackTrace) {
      debugPrint('[SMAP] Error al cargar: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        setState(() {
          _smapErrorMessage = e.toString();
        });
      }
    } finally {
      debugPrint('[SMAP] Ejecutando finally.');

      if (mounted) {
        setState(() {
          _isLoadingSmap = false;
        });
      }
    }
  }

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
            final weather = await selectClosestObservation(
        stations: selectedStations,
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

      final aoi = _aoiService.build(
        userLat: location.latitude,
        userLon: location.longitude,
        stations: selectedStations,
      );
      if (!mounted) return;
      setState(() => _areaOfInterest = aoi);

      await Future.wait([
        _loadRainLayer(aoi, location.latitude, location.longitude),
        _loadTerrainLayer(aoi.bounds),
        _loadSatelliteLayer(aoi, forceCatalogCheck: forceRefresh),
        _loadSmapLayer(aoi.bounds),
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

      if (_satelliteCache.shouldCheckCatalog(aoiKey, force: forceCatalogCheck)) {
        try {
          final now = DateTime.now().toUtc();
          final acquisitions = await _sentinelHubService.searchAcquisitions(
            bounds: aoi.bounds,
            from: now.subtract(const Duration(days: 30)),
            to: now,
          );

          // De la más nueva a la más vieja
          acquisitions.sort(
            (a, b) => b.acquisitionDateUtc.compareTo(a.acquisitionDateUtc),
          );

          for (final acq in acquisitions) {
            final cacheKey = SatelliteCacheStore.buildCacheKey(
              aoiKey: aoiKey,
              acquisition: acq,
              width: _rasterSize,
              height: _rasterSize,
              evalscriptVersion: SentinelHubService.evalscriptVersion,
            );

            SatelliteCacheEntry? entry = _satelliteCache.getEntry(cacheKey);

            if (entry == null) {
              // Muy nublada: no vale la pena descargarla
              if ((acq.cloudCoverPercent ?? 0) > 70) continue;

              final bytes =
                  await _sentinelHubService.fetchMultiIndexGeoTiffBytes(
                bounds: aoi.bounds,
                acquisitionDateUtc: acq.acquisitionDateUtc,
                width: _rasterSize,
                height: _rasterSize,
              );

              final decoded = _geoTiffDecoder.decodeMultiBand(
                bytes: bytes,
                bounds: aoi.bounds,
                acquisitionDate: acq.acquisitionDateUtc,
              );

              final isUsable =
                  decoded.isUsable(minValidFraction: _minValidAoiFraction);

              entry = SatelliteCacheEntry(
                cacheKey: cacheKey,
                aoiKey: aoiKey,
                acquisitionId: acq.id,
                acquisitionDateUtc: acq.acquisitionDateUtc,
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
          // Sin conexión u otro error: seguimos con lo que haya en caché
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
    if (!mounted) return;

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

      final terrainDirectory = Directory(
        '${appDirectory.path}/terrain',
      );

      await terrainDirectory.create(recursive: true);

      final terrainFile = File(
        '${terrainDirectory.path}/terrain_current.tif',
      );

      await terrainFile.writeAsBytes(
        download.bytes,
        flush: true,
      );

      final terrainRaster = _terrainDecoder.decode(
        terrainFile.path,
      );

      final pngBytes = TerrainRenderer.render(terrainRaster);

      final terrainImage = MemoryImage(pngBytes);

      if (!mounted) return;

      setState(() {
        _terrainRaster = terrainRaster;
        _terrainImage = terrainImage;
        _terrainBounds = terrainRaster.bounds;
      });

      debugPrint(
        '[Terrain] DTM cargado: '
        '${terrainRaster.width}x${terrainRaster.height} | '
        'mín=${terrainRaster.minElevation.toStringAsFixed(1)} m | '
        'máx=${terrainRaster.maxElevation.toStringAsFixed(1)} m | '
        'media=${terrainRaster.meanElevation.toStringAsFixed(1)} m',
      );

    } catch (e) {
      debugPrint('[Terrain] Error: $e');

      if (mounted) {
        setState(() {
          _terrainErrorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingTerrain = false;
        });
      }
    }
  }

  Future<void> _loadRainLayer(AreaOfInterest aoi, double lat, double lon) async {
    try {
      final rain = await _rainService.load(latitude: lat, longitude: lon, bounds: aoi.bounds,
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
    final swRender = Stopwatch()..start();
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

    swRender.stop();
    debugPrint(
      '[Satellite] Render 3 PNGs (v${NdviImageRenderer.paletteVersion}): '
      '${swRender.elapsedMilliseconds} ms',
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
    if (_activeCacheKey == entry.cacheKey &&
        _memoryImages.length == GeoTiffDecoder.bandOrder.length) {
      if (!mounted) return;
      setState(() {
        _activeBounds = bounds;
        _activeAcquisitionDate = entry.acquisitionDateUtc;
      });
      return;
    }

    final loaded = <SpectralIndexType, MemoryImage>{};
    bool needsRegeneration = false;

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
      loaded[type] = MemoryImage(png);
    }

    if (needsRegeneration) {
      final geoTiffBytes =
          await _satelliteCache.readGeoTiffBytes(entry.cacheKey);
      if (geoTiffBytes == null) {
        throw Exception('Falta el GeoTIFF original en caché local.');
      }

      debugPrint(
        '[Satellite] Regenerando PNGs localmente desde GeoTIFF '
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
          ..addAll(loaded);
      });
    }

    if (!mounted) return;
    setState(() {
      _activeBounds = bounds;
      _activeAcquisitionDate = entry.acquisitionDateUtc;
    });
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
                if (s.qcStatus != null) Text('Estado QC: ${s.qcStatus}'),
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
    final hasActiveImage = _memoryImages[_selectedIndex] != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Estaciones + satelites'),
        actions: [
          IconButton(
            onPressed: _isLoading || _isLoadingIndex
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
              : () => setState(
                  () => _showTerrainOverlay = !_showTerrainOverlay,
              ),
            tooltip: _showTerrainOverlay
              ? 'Ocultar Relieve'
              : 'Mostrar Relieve',
            child: Icon(
              _showTerrainOverlay
                ? Icons.terrain
                : Icons.terrain_outlined,
            ),
          ),
          const SizedBox(height: 12,),
          FloatingActionButton.small(
            heroTag: 'toggleRain',
            onPressed: _rain == null
              ? null
              : () => setState(() => _showRain = !_showRain),
            tooltip: 'Lluvia 24 h: ${_rain?.mmAtUser ?? "-"} mm',
            child: Icon(_showRain ? Icons.umbrella : Icons.umbrella_outlined),
          ),
          const SizedBox(height: 12,),
          FloatingActionButton.small(
            heroTag: 'testSmap',
            onPressed: _isTestingSmap ? null : _testSmap,
            tooltip: 'probar NASA SMAP',
            child: _isTestingSmap
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.science),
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

          // Si todavía no hay imágenes en memoria para el AOI, cargarlas.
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
        .where((s) => s.distanceKm <= _selectedRadiusKm)
        .toList();
    final selectedStations = _selectedStations;
    final selectedIds = {
      for (final s in selectedStations) s.station.id,
    };
    final otherVisibleStations = visibleStations.where(
      (s) => !selectedIds.contains(s.station.id),
    );

    final activeImage = _memoryImages[_selectedIndex];
    final activeIndexName = _selectedIndex.name.toUpperCase();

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
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.multiriskai',
            ),
            if (_showOverlay && activeImage != null && _activeBounds != null)
              OverlayImageLayer(
                overlayImages: [
                  OverlayImage(
                    imageProvider: activeImage,
                    bounds: LatLngBounds(
                      LatLng(_activeBounds!.south, _activeBounds!.west),
                      LatLng(_activeBounds!.north, _activeBounds!.east),
                    ),
                    opacity: 1,
                    gaplessPlayback: true,
                  ),
                ],
              ),

            if (_showTerrainOverlay &&
              _terrainImage != null &&
              _terrainBounds != null)
            OverlayImageLayer(
              overlayImages: [
                OverlayImage(
                  imageProvider: _terrainImage!,
                  bounds: LatLngBounds(
                    LatLng(
                      _terrainBounds!.south,
                      _terrainBounds!.west,
                    ),
                    LatLng(
                      _terrainBounds!.north,
                      _terrainBounds!.east,
                    ),
                  ),
                  opacity: 1,
                  gaplessPlayback: true,
                ),
              ],
            ),

            if (_showRain && _rain != null)
              OverlayImageLayer(
                overlayImages: [
                  OverlayImage(
                    imageProvider: _rainImage!,
                    bounds: LatLngBounds(
                      LatLng(_rain!.south, _rain!.west),
                      LatLng(_rain!.north, _rain!.east),
                    ),
                    filterQuality: FilterQuality.none,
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
                  for (final station in selectedStations)
                    _buildCoverageCircle(
                      station,
                      isNearest: identical(station, _nearestStation),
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
                  (item) => _buildStationMarker(item, isSelected: false),
                ),
                ...selectedStations.map(
                  (item) => _buildStationMarker(item, isSelected: true),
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
                  'Error al obtener $activeIndexName:\n$_indexErrorMessage',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ),
          ),
        if (_errorMessage != null || (!_isLoading && visibleStations.isEmpty))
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