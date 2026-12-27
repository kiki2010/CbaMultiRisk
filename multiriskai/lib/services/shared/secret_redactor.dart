/*
Secret Redactor
  File location: ../lib/services/secret_redactor.dart

  Objective: Hide the API in messages that might end up in logs or on the screen.

  18 / 12 / 2026

  Made by Kiki 🕵️‍♀️
*/

final RegExp _secretParam = RegExp(
  r'(apiKey|appid|api_key)=[^&\s,)"]+',
  caseSensitive: false,
);

String redactSecrets(String text) {
  return text.replaceAllMapped(
    _secretParam, 
    (m) => '${m[1]}=***',
  );
}