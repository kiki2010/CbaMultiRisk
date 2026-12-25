/*
Api Confi
  File location: ../lib/config/api_config.dart
  Date: 23 / 12 / 2026
  Made by 'Kiki' 🔑
*/

import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConfig {
  ApiConfig._();

  // Sentinel Hub ヽ(✿ﾟ▽ﾟ)ノ
  static const String sentinelTokenUrl = 'https://identity.dataspace.copernicus.eu/auth/realms/CDSE/protocol/openid-connect/token';
  static const String sentinelCatalogUrl = 'https://sh.dataspace.copernicus.eu/catalog/v1/search';
  static const String sentinelProcessUrl = 'https://sh.dataspace.copernicus.eu/process/v1';

  static Uri get sentinelTokenUri => Uri.parse(sentinelTokenUrl);
  static Uri get sentinelCatalogUri => Uri.parse(sentinelCatalogUrl);
  static Uri get sentinelProcessUri => Uri.parse(sentinelProcessUrl);

  static String get sentinelClientId => dotenv.env['SENTINEL_CLIENT_ID']?.trim() ?? '';
  static String get sentinelClientSecret => dotenv.env['SENTINEL_CLIENT_SECRET']?.trim() ?? '';

  static bool get hasSentinelCredentials => sentinelClientId.isNotEmpty && sentinelClientSecret.isNotEmpty;

  // OpenTopogaphy (●'◡'●)
  static String get openTopographyApiKey => dotenv.env['OPENTOPOGRAPHY_API_KEY']?.trim() ?? '';
  static bool get hasOpenTopographyApiKey => openTopographyApiKey.isNotEmpty;

  // Weather Underground (‾◡◝)
  static String get weatherUndergroundApiKey => dotenv.env['WEATHER_UNDERGROUND_API_KEY']?.trim() ?? '';
  static bool get hasWeatherUndergroundApiKey => weatherUndergroundApiKey.isNotEmpty;

  // NASA GPM IMERG (´▽`ʃ♡ƪ)
  static const String gpmBaseUrl = 'https://jsimpsonhttps.pps.eosdis.nasa.gov';

  static const String gpmGisPath = '/imerg/gis/early';
  static const String gpmVersion = 'V07B';
  static const String gpmRun = 'Early';

  static Uri get gpmBaseUri => Uri.parse(gpmBaseUrl);

  static Uri get gpmDirectoryUri => gpmBaseUri.replace(path: '$gpmGisPath/');

  static String get gpmPpsEmail => dotenv.env['GPM_PPS_EMAIL']?.trim().toLowerCase() ?? '';

  static bool get hasGpmCredentials => gpmPpsEmail.isNotEmpty;

  // NASA SMAP L4 ☆*: .｡. o(≧▽≦)o .｡.:*☆
  static const String smapProductId = 'SPL4SMAU';
  static const String smapProductVersion = '008';
  static const String smapConceptId = 'C3480440639-NSIDC_CPRD';

  static const String smapHarmonyBaseUrl = 'https://harmony.earthdata.nasa.gov';

  static Uri get smapRangesetUri => Uri.parse(
    '$smapHarmonyBaseUrl/$smapConceptId/'
    'ogc-api-coverages/1.0.0/collections/'
    'parameter_vars/coverage/rangeset',
  );

  static String get nasaEarthdataToken => dotenv.env['NASA_EARTHDATA_TOKEN']?.trim() ?? '';

  static bool get hasSmapCredentials => nasaEarthdataToken.isNotEmpty;
}