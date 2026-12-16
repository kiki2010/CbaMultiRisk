class SentinelHubConfig {
  SentinelHubConfig._();

  static const String baseUrl = 'http://10.0.2.2:8000';

  static const String ndviEndpoint = '/api/ndvi';

  static Uri get ndviUri => Uri.parse('$baseUrl$ndviEndpoint');
}