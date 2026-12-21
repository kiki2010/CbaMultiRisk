import 'package:flutter_dotenv/flutter_dotenv.dart';

class OpenTopographyConfig {
  OpenTopographyConfig._();

  static String get apiKey =>
      dotenv.env['OPENTOPOGRAPHY_API_KEY']?.trim() ?? '';

  static bool get hasApiKey => apiKey.isNotEmpty;
}