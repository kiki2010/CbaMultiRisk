/*
SMAP Cache Store
  File location: ../lib/services/smap_cache_store.dart
  25/12/2026
  Made by ki 🐟
*/
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class SmapCachedGranule {
  final String granuleId;
  final Uint8List bytes;
  final DateTime downloadedAtUtc;

  const SmapCachedGranule({
    required this.granuleId,
    required this.bytes,
    required this.downloadedAtUtc,
  });
}

class SmapCacheStore {
  static const String _directoryName = 'smap_cache';

  Future<Directory> get _directory async {
    final base = await getApplicationSupportDirectory();
    final directory = Directory('${base.path}/$_directoryName');

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
  }

  String _safeName(String value) =>
      base64Url.encode(utf8.encode(value)).replaceAll('=', '');

  Future<Directory> _queryDirectory(String key) async {
    final base = await _directory;
    final directory = Directory('${base.path}/${_safeName(key)}');

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return directory;
  }

  Future<void> saveAll({
    required String key,
    required List<SmapCachedGranule> granules,
  }) async {
    final directory = await _queryDirectory(key);
    final entries = <Map<String, dynamic>>[];

    for (var i = 0; i < granules.length; i++) {
      final granule = granules[i];
      final filename = 'granule_$i.tif';

      await File('${directory.path}/$filename').writeAsBytes(
        granule.bytes,
        flush: true,
      );

      entries.add({
        'granuleId': granule.granuleId,
        'filename': filename,
        'downloadedAtUtc':
            granule.downloadedAtUtc.toUtc().toIso8601String(),
        'sizeBytes': granule.bytes.length,
      });
    }

    final manifest = File('${directory.path}/manifest.json');

    await manifest.writeAsString(
      jsonEncode({
        'key': key,
        'granules': entries,
      }),
      flush: true,
    );
  }

  Future<List<SmapCachedGranule>> readAll(String key) async {
    final base = await _directory;
    final directory = Directory('${base.path}/${_safeName(key)}');

    final manifestFile = File('${directory.path}/manifest.json');

    if (!await manifestFile.exists()) return [];

    try {
      final decoded = jsonDecode(await manifestFile.readAsString());

      if (decoded is! Map<String, dynamic> ||
          decoded['granules'] is! List) {
        return [];
      }

      final result = <SmapCachedGranule>[];

      for (final item in decoded['granules']) {
        if (item is! Map) continue;

        final filename = item['filename']?.toString();
        final granuleId = item['granuleId']?.toString();

        if (filename == null ||
            granuleId == null ||
            filename.contains('/') ||
            filename.contains(r'\')) {
          continue;
        }

        final file = File('${directory.path}/$filename');

        if (!await file.exists()) continue;

        final date = DateTime.tryParse(
          item['downloadedAtUtc']?.toString() ?? '',
        );

        if (date == null) continue;

        result.add(
          SmapCachedGranule(
            granuleId: granuleId,
            bytes: await file.readAsBytes(),
            downloadedAtUtc: date.toUtc(),
          ),
        );
      }

      return result;
    } catch (_) {
      return [];
    }
  }

  Future<void> delete(String key) async {
    final base = await _directory;
    final directory = Directory('${base.path}/${_safeName(key)}');

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}