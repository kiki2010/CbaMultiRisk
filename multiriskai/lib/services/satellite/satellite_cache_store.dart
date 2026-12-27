/*
Satellite Persistent Cache Store (GeoTIFF + versioned PNGs + manifest.json)
  File location: ../lib/services/satellite_cache_store.dart
  Date: 22 / 12 / 2026

  Comments: Supports individual acquisitions and temporal composites.

  Made by 'Kiki' 💾
*/
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../models/geo/geo_models.dart';
import '../../models/satellite/spectral_index_models.dart';
import 'sentinel/sentinel_hub.dart';

class SatelliteCacheEntry {
  final String cacheKey;
  final String aoiKey;
  final String acquisitionId;
  final DateTime acquisitionDateUtc;
  final DateTime cachedAtUtc;
  final int width;
  final int height;
  final String evalscriptVersion;
  final double validFraction;
  final bool isUsable;
  final bool hasGeoTiff;

  final bool isComposite;
  final DateTime? periodStartUtc;
  final DateTime? periodEndUtc;

  const SatelliteCacheEntry({
    required this.cacheKey,
    required this.aoiKey,
    required this.acquisitionId,
    required this.acquisitionDateUtc,
    required this.cachedAtUtc,
    required this.width,
    required this.height,
    required this.evalscriptVersion,
    required this.validFraction,
    required this.isUsable,
    required this.hasGeoTiff,
    this.isComposite = false,
    this.periodStartUtc,
    this.periodEndUtc,
  });

  Map<String, dynamic> toJson() => {
        'cacheKey': cacheKey,
        'aoiKey': aoiKey,
        'acquisitionId': acquisitionId,
        'acquisitionDateUtc': acquisitionDateUtc.toUtc().toIso8601String(),
        'cachedAtUtc': cachedAtUtc.toUtc().toIso8601String(),
        'width': width,
        'height': height,
        'evalscriptVersion': evalscriptVersion,
        'validFraction': validFraction,
        'isUsable': isUsable,
        'hasGeoTiff': hasGeoTiff,
        'isComposite': isComposite,
        'periodStartUtc': periodStartUtc?.toUtc().toIso8601String(),
        'periodEndUtc': periodEndUtc?.toUtc().toIso8601String(),
      };

  factory SatelliteCacheEntry.fromJson(Map<String, dynamic> json) {
    return SatelliteCacheEntry(
      cacheKey: json['cacheKey'] as String,
      aoiKey: json['aoiKey'] as String,
      acquisitionId: json['acquisitionId'] as String,
      acquisitionDateUtc:
          DateTime.parse(json['acquisitionDateUtc'] as String).toUtc(),
      cachedAtUtc: DateTime.parse(json['cachedAtUtc'] as String).toUtc(),
      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),
      evalscriptVersion: json['evalscriptVersion'] as String,
      validFraction: (json['validFraction'] as num).toDouble(),
      isUsable: json['isUsable'] as bool,
      hasGeoTiff: json['hasGeoTiff'] as bool? ?? false,
      isComposite: json['isComposite'] as bool? ?? false,
      periodStartUtc: json['periodStartUtc'] == null
          ? null
          : DateTime.parse(json['periodStartUtc'] as String).toUtc(),
      periodEndUtc: json['periodEndUtc'] == null
          ? null
          : DateTime.parse(json['periodEndUtc'] as String).toUtc(),
    );
  }
}

class SatelliteCacheStore {
  static const String _rootFolderName = 'satellite_cache';
  static const String _manifestFileName = 'manifest.json';
  static const String _geoTiffFileName = 'raw_indices.tif';

  static const Duration maxHistoryAge = Duration(days: 30);
  static const Duration catalogCheckInterval = Duration(hours: 12);

  Directory? _rootDir;

  final Map<String, SatelliteCacheEntry> _entries = {};
  final Map<String, DateTime> _lastCatalogCheckByAoi = {};

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory('${supportDir.path}/$_rootFolderName');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    _rootDir = dir;

    await _loadManifest();
    await pruneExpired();

    _initialized = true;
  }

  static String buildAoiKey(GeoBound bounds) {
    return [
      bounds.west.toStringAsFixed(4),
      bounds.south.toStringAsFixed(4),
      bounds.east.toStringAsFixed(4),
      bounds.north.toStringAsFixed(4),
    ].join('_');
  }

  static String buildCacheKey({
    required String aoiKey,
    required SentinelAcquisition acquisition,
    required int width,
    required int height,
    required String evalscriptVersion,
  }) {
    final raw = [
      'S2L2A',
      'ACQUISITION',
      acquisition.id,
      acquisition.acquisitionDateUtc.toUtc().toIso8601String(),
      aoiKey,
      '${width}x$height',
      evalscriptVersion,
    ].join('|');

    return 'acq_${_fnv1aHex(raw)}';
  }

  static String buildCompositeCacheKey({
    required String aoiKey,
    required DateTime periodStartUtc,
    required DateTime periodEndUtc,
    required int width,
    required int height,
    required String evalscriptVersion,
  }) {
    final raw = [
      'S2L2A',
      'TEMPORAL_COMPOSITE',
      periodStartUtc.toUtc().toIso8601String(),
      periodEndUtc.toUtc().toIso8601String(),
      aoiKey,
      '${width}x$height',
      evalscriptVersion,
    ].join('|');

    return 'composite_${_fnv1aHex(raw)}';
  }

  static String _fnv1aHex(String input) {
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask = BigInt.parse('ffffffffffffffff', radix: 16);

    for (final byte in utf8.encode(input)) {
      hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
    }

    return hash.toRadixString(16).padLeft(16, '0');
  }

  bool shouldCheckCatalog(String aoiKey, {bool force = false}) {
    if (force) return true;

    final lastCheck = _lastCatalogCheckByAoi[aoiKey];

    if (lastCheck == null) return true;

    return DateTime.now().toUtc().difference(lastCheck) >=
        catalogCheckInterval;
  }

  Future<void> markCatalogChecked(String aoiKey) async {
    await init();

    _lastCatalogCheckByAoi[aoiKey] = DateTime.now().toUtc();

    await _saveManifest();
  }

  SatelliteCacheEntry? getEntry(String cacheKey) => _entries[cacheKey];

  SatelliteCacheEntry? getLatestUsableForAoi(String aoiKey) {
    final matches = _entries.values
        .where(
          (entry) =>
              entry.aoiKey == aoiKey &&
              !entry.isComposite &&
              entry.isUsable &&
              entry.hasGeoTiff,
        )
        .toList()
      ..sort(
        (a, b) => b.acquisitionDateUtc.compareTo(a.acquisitionDateUtc),
      );

    return matches.isEmpty ? null : matches.first;
  }

  SatelliteCacheEntry? getBestForAoi(
    String aoiKey, {
      required double goodFraction,
    }) {
      final matches = _entries.values
        .where((e) =>
          e.aoiKey == aoiKey &&
          !e.isComposite &&
          e.isUsable &&
          e.evalscriptVersion == SentinelHubService.evalscriptVersion)
        .toList()
      ..sort((a, b) => b.acquisitionDateUtc.compareTo(a.acquisitionDateUtc));

      if (matches.isEmpty) return null;

      for (final entry in matches) {
        if (entry.validFraction >= goodFraction) return entry;
      }

      return matches.reduce(
        (a, b) => b.validFraction > a.validFraction ? b : a,
      );
    }

  SatelliteCacheEntry? getLatestCompositeForAoi(String aoiKey) {
    final matches = _entries.values
        .where(
          (entry) =>
              entry.aoiKey == aoiKey &&
              entry.isComposite &&
              entry.isUsable &&
              entry.hasGeoTiff,
        )
        .toList()
      ..sort(
        (a, b) => b.acquisitionDateUtc.compareTo(a.acquisitionDateUtc),
      );

    return matches.isEmpty ? null : matches.first;
  }

  Future<Uint8List?> readGeoTiffBytes(String cacheKey) async {
    await init();

    final file = File(
      '${_entryDir(cacheKey).path}/$_geoTiffFileName',
    );

    if (!await file.exists()) return null;

    return file.readAsBytes();
  }

  Future<Uint8List?> readPngBytes({
    required String cacheKey,
    required SpectralIndexType indexType,
    required int paletteVersion,
  }) async {
    await init();

    final file = File(
      '${_entryDir(cacheKey).path}/'
      '${_pngFileName(indexType, paletteVersion)}',
    );

    if (!await file.exists()) return null;

    return file.readAsBytes();
  }

  Future<void> saveGeoTiff({
    required SatelliteCacheEntry entry,
    required Uint8List bytes,
  }) async {
    await init();

    final dir = _entryDir(entry.cacheKey);

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final file = File('${dir.path}/$_geoTiffFileName');

    await file.writeAsBytes(bytes, flush: true);

    _entries[entry.cacheKey] = SatelliteCacheEntry(
      cacheKey: entry.cacheKey,
      aoiKey: entry.aoiKey,
      acquisitionId: entry.acquisitionId,
      acquisitionDateUtc: entry.acquisitionDateUtc,
      cachedAtUtc: entry.cachedAtUtc,
      width: entry.width,
      height: entry.height,
      evalscriptVersion: entry.evalscriptVersion,
      validFraction: entry.validFraction,
      isUsable: entry.isUsable,
      hasGeoTiff: true,
      isComposite: entry.isComposite,
      periodStartUtc: entry.periodStartUtc,
      periodEndUtc: entry.periodEndUtc,
    );

    await _saveManifest();
  }

  Future<void> recordUnusableScene(SatelliteCacheEntry entry) async {
    await init();

    _entries[entry.cacheKey] = entry;

    await _saveManifest();
  }

  Future<void> savePng({
    required String cacheKey,
    required SpectralIndexType indexType,
    required int paletteVersion,
    required Uint8List pngBytes,
  }) async {
    await init();

    final dir = _entryDir(cacheKey);

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final file = File(
      '${dir.path}/${_pngFileName(indexType, paletteVersion)}',
    );

    await file.writeAsBytes(pngBytes, flush: true);
  }

  Future<void> pruneExpired() async {
    if (_rootDir == null) return;

    final cutoff = DateTime.now().toUtc().subtract(maxHistoryAge);

    final expiredKeys = _entries.values
        .where((entry) => entry.acquisitionDateUtc.isBefore(cutoff))
        .map((entry) => entry.cacheKey)
        .toList();

    for (final key in expiredKeys) {
      final dir = _entryDir(key);

      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }

      _entries.remove(key);
    }

    if (expiredKeys.isNotEmpty) {
      debugPrint(
        '[SatelliteCache] Limpiadas ${expiredKeys.length} '
        'entradas con más de 30 días.',
      );

      await _saveManifest();
    }
  }

  Directory _entryDir(String cacheKey) {
    return Directory('${_rootDir!.path}/$cacheKey');
  }

  File get _manifestFile {
    return File('${_rootDir!.path}/$_manifestFileName');
  }

  static String _pngFileName(
    SpectralIndexType indexType,
    int paletteVersion,
  ) {
    return '${indexType.name}_v$paletteVersion.png';
  }

  Future<void> _loadManifest() async {
    try {
      if (!await _manifestFile.exists()) return;

      final content = await _manifestFile.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;

      final rawEntries =
          json['entries'] as Map<String, dynamic>? ?? const {};

      _entries.clear();

      for (final item in rawEntries.entries) {
        _entries[item.key] = SatelliteCacheEntry.fromJson(
          item.value as Map<String, dynamic>,
        );
      }

      final rawChecks =
          json['lastCatalogCheckByAoi'] as Map<String, dynamic>? ?? const {};

      _lastCatalogCheckByAoi.clear();

      for (final item in rawChecks.entries) {
        final parsed = DateTime.tryParse(item.value as String)?.toUtc();

        if (parsed != null) {
          _lastCatalogCheckByAoi[item.key] = parsed;
        }
      }
    } catch (e) {
      debugPrint(
        '[SatelliteCache] Error leyendo manifest, reiniciando: $e',
      );

      _entries.clear();
      _lastCatalogCheckByAoi.clear();
    }
  }

  Future<void> _saveManifest() async {
    try {
      final json = {
        'entries': {
          for (final item in _entries.entries)
            item.key: item.value.toJson(),
        },
        'lastCatalogCheckByAoi': {
          for (final item in _lastCatalogCheckByAoi.entries)
            item.key: item.value.toIso8601String(),
        },
      };

      await _manifestFile.writeAsString(
        jsonEncode(json),
        flush: true,
      );
    } catch (e) {
      debugPrint(
        '[SatelliteCache] Error guardando manifest: $e',
      );
    }
  }
}