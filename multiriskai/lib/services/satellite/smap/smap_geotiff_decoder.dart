/*
SMAP GeoTIFF Decoder (una banda Float32)
  File location: ../lib/services/smap_geotiff_decoder.dart

  25/12/2026
Made by KIKI!
*/

import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:typed_data';

import '../../../models/satellite/smap_models.dart';

class SmapDecodeException implements Exception {
  final String message;
  const SmapDecodeException(this.message);

  @override
  String toString() => 'SmapDecodeException: $message';
}

class SmapGeoTiffDecoder {
  static const double _defaultNoData = -9999;

  SmapRaster decode({
    required Uint8List bytes,
    required SmapVariable variable,
    required DateTime startUtc,
    required DateTime endUtc,
    required String granuleId,
  }) {
    try {
      final tiff = _Tiff(bytes);

      final width = tiff.one(256), height = tiff.one(257);
      if (width <= 0 || height <= 0 || width * height > 4000000) {
        throw const SmapDecodeException('Dimensiones inválidas.');
      }

      if (tiff.one(277, 1) != 1 ||
          tiff.one(258) != 32 ||
          tiff.one(339, 1) != 3) {
        throw const SmapDecodeException('Se esperaba una banda Float32.');
      }

      final values = _readPixels(tiff, width, height);
      final noData = double.tryParse(tiff.text(42113)) ?? _defaultNoData;
      final noData32 = (Float32List(1)..[0] = noData)[0];

      final valid = Uint8List(values.length);
      for (var i = 0; i < values.length; i++) {
        final v = values[i];
        if (v.isFinite && v != noData32 && v >= 0 && v <= 1) {
          valid[i] = 1;
        }
      }

      return SmapRaster(
        variable: variable,
        grid: _readGrid(tiff, width, height),
        values: values,
        validPixels: valid,
        noDataValue: noData,
        startUtc: startUtc.toUtc(),
        endUtc: endUtc.toUtc(),
        granuleId: granuleId,
      );
    } on SmapDecodeException {
      rethrow;
    } catch (e) {
      throw SmapDecodeException('GeoTIFF ilegible: $e');
    }
  }

  
  SmapGrid _readGrid(_Tiff tiff, int width, int height) {
    final scale = tiff.numbers(33550);
    final tie = tiff.numbers(33922);

    if (scale.length < 2 || tie.length < 6) {
      throw const SmapDecodeException(
        'Falta la georreferenciación.',
      );
    }

    final keys = tiff.numbers(34735);
    final doubles = tiff.numbers(34736);

    final geo = <int, int>{};

    if (keys.length >= 4) {
      final numberOfKeys = keys[3].toInt();

      for (var i = 0; i < numberOfKeys; i++) {
        final offset = 4 + i * 4;

        if (offset + 3 >= keys.length) break;

        final keyId = keys[offset].toInt();
        final location = keys[offset + 1].toInt();
        final count = keys[offset + 2].toInt();
        final valueOffset = keys[offset + 3].toInt();

        if (location == 0 && count == 1) {
          geo[keyId] = valueOffset;
        }
      }
    }

    bool near(double actual, double expected) {
      return (actual - expected).abs() < 0.000001;
    }

    final isEaseGrid2 =
        geo[1024] == 1 &&
        geo[1025] == 1 &&
        geo[2050] == 6326 &&
        geo[2054] == 9102 &&
        geo[3072] == 32767 &&
        geo[3074] == 32767 &&
        geo[3075] == 28 &&
        geo[3076] == 9001 &&
        doubles.length >= 7 &&
        near(doubles[0].toDouble(), 0.0) &&
        near(doubles[1].toDouble(), 30.0) &&
        near(doubles[2].toDouble(), 0.0) &&
        near(doubles[3].toDouble(), 0.0) &&
        near(doubles[4].toDouble(), 298.257223563) &&
        near(doubles[5].toDouble(), 6378137.0);

    final int? epsg;

    if (geo[3072] == 6933) {
      epsg = 6933;
    } else if (geo[2048] == 4326) {
      epsg = 4326;
    } else if (isEaseGrid2) {
      epsg = 6933;
      print('[SMAP] CRS personalizado identificado como EPSG:6933.');
    } else {
      throw SmapDecodeException(
        'CRS no soportado. '
        'ProjectedCSType=${geo[3072]}, '
        'GeographicType=${geo[2048]}, '
        'Projection=${geo[3075]}.',
      );
    }

    final shift = geo[1025] == 2 ? 0.5 : 0.0;

    return SmapGrid(
      epsg: epsg,
      width: width,
      height: height,
      originX: tie[3] - (tie[0] + shift) * scale[0],
      originY: tie[4] + (tie[1] + shift) * scale[1],
      cellWidth: scale[0].toDouble(),
      cellHeight: scale[1].toDouble(),
    );
  }


  Float32List _readPixels(_Tiff tiff, int width, int height) {
    final compression = tiff.one(259, 1);
    final predictor = tiff.one(317, 1);

    if (![1, 8, 32946].contains(compression) ||
        ![1, 2, 3].contains(predictor)) {
      throw SmapDecodeException(
        'Compresión $compression / predictor $predictor no soportados.',
      );
    }

    final tiled = tiff.has(322);
    final blockW = tiled ? tiff.one(322) : width;
    final blockH = tiled
        ? tiff.one(323)
        : tiff.one(278, height).clamp(1, height);

    final offsets = tiff.numbers(tiled ? 324 : 273);
    final counts = tiff.numbers(tiled ? 325 : 279);
    final across = (width + blockW - 1) ~/ blockW;

    final out = Float32List(width * height);

    for (var b = 0; b < offsets.length; b++) {
      final x0 = (b % across) * blockW;
      final y0 = (b ~/ across) * blockH;
      final rows = tiled ? blockH : (height - y0).clamp(0, blockH);

      var raw = Uint8List.sublistView(
        tiff.bytes,
        offsets[b].toInt(),
        offsets[b].toInt() + counts[b].toInt(),
      );

      if (compression != 1) {
        raw = Uint8List.fromList(zlib.decode(raw));
      }

      for (var r = 0; r < rows && y0 + r < height; r++) {
        final row = Uint8List.fromList(
          Uint8List.sublistView(
            raw,
            r * blockW * 4,
            (r + 1) * blockW * 4,
          ),
        );

        final data = ByteData.sublistView(row);
        var endian = tiff.endian;

        if (predictor == 2) {
          for (var i = 4; i < row.length; i += 4) {
            data.setUint32(
              i,
              (data.getUint32(i, endian) +
                      data.getUint32(i - 4, endian)) &
                  0xFFFFFFFF,
              endian,
            );
          }
        } else if (predictor == 3) {
          for (var i = 1; i < row.length; i++) {
            row[i] = (row[i] + row[i - 1]) & 0xFF;
          }

          final planes = Uint8List.fromList(row);

          for (var i = 0; i < blockW; i++) {
            for (var k = 0; k < 4; k++) {
              row[i * 4 + k] = planes[k * blockW + i];
            }
          }

          endian = Endian.big;
        }

        for (var c = 0; c < blockW && x0 + c < width; c++) {
          out[(y0 + r) * width + x0 + c] =
              data.getFloat32(c * 4, endian);
        }
      }
    }

    return out;
  }
}

class _Tiff {
  _Tiff(this.bytes) : _data = ByteData.sublistView(bytes) {
    endian = bytes[0] == 0x49 ? Endian.little : Endian.big;

    if ((bytes[0] != 0x49 && bytes[0] != 0x4D) || _u16(2) != 42) {
      throw const SmapDecodeException('No es un TIFF clásico.');
    }

    final ifd = _u32(4);

    for (var i = 0; i < _u16(ifd); i++) {
      final at = ifd + 2 + i * 12;
      _entries[_u16(at)] = at;
    }
  }

  final Uint8List bytes;
  final ByteData _data;
  late final Endian endian;
  final _entries = <int, int>{};

  int _u16(int at) => _data.getUint16(at, endian);
  int _u32(int at) => _data.getUint32(at, endian);

  bool has(int tag) => _entries.containsKey(tag);

  List<num> numbers(int tag) {
    final at = _entries[tag];

    if (at == null) return const [];

    final type = _u16(at + 2);
    final count = _u32(at + 4);

    final size = const {
      1: 1,
      2: 1,
      3: 2,
      4: 4,
      12: 8,
    }[type];

    if (size == null) return const [];

    final start = count * size <= 4 ? at + 8 : _u32(at + 8);

    return [
      for (var i = 0; i < count; i++)
        switch (type) {
          3 => _u16(start + i * 2),
          4 => _u32(start + i * 4),
          12 => _data.getFloat64(start + i * 8, endian),
          _ => _data.getUint8(start + i),
        },
    ];
  }

  int one(int tag, [int? orElse]) {
    final list = numbers(tag);

    if (list.isNotEmpty) return list.first.toInt();
    if (orElse != null) return orElse;

    throw SmapDecodeException('Falta el tag TIFF $tag.');
  }

  String text(int tag) => ascii
      .decode([
        for (final c in numbers(tag))
          if (c != 0) c.toInt(),
      ])
      .trim();
}