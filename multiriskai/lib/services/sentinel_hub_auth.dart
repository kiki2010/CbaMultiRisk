/*
Auth for API (Sentinel)
  File location: ../lib/services/sentinel_hub_auth.dart
  Date: 16 / 12 / 2026
  
  Made by 'Kiki' 🔏
*/

import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config/sentinel_hub_config.dart';

class SentinelHubAuth {
  final http.Client _client;

  SentinelHubAuth({
    http.Client? client,
  }): _client = client ?? http.Client();

  Future<String> getAccessToken({
    required String clientId,
    required String clientSecret,
  }) async {
    final credentials = base64Encode(
      utf8.encode('$clientId:$clientSecret'),
    );

    final response = await _client.post(
      SentinelHubConfig.tokenUri,
      headers: {
        'Authorization': 'Basic $credentials',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: {
        'grant_type': 'client_credentials',
      },
    );

    if (response.statusCode != 200) {
      throw Exception(
        'error de autentificación: ${response.statusCode}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    final token = data['access_token'] as String?;

    if (token == null || token.isEmpty) {
      throw Exception('La respuesta no contiene un access token.');
    }

    return token;
  }

  void dispose() {
    _client.close();
  }
}