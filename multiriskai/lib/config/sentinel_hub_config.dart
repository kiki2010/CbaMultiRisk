/*
Sentinel Config
  File location: ../lib/config/sentinel_hub_config.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 💀
*/
class SentinelHubConfig {
  SentinelHubConfig._();

  static const String tokenUrl =
    'https://identity.dataspace.copernicus.eu/auth/realms/CDSE/protocol/openid-connect/token';
  
  static const String processUrl =
    'https://sh.dataspace.copernicus.eu/process/v1';
  
  static Uri get tokenUri => Uri.parse(tokenUrl);

  static Uri get processUri => Uri.parse(processUrl);
}