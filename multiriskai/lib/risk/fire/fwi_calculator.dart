/*
FWI Calculator
  File Location: lib/risk/fire/fwi_calculator.dart

Made by Kiki!
*/

// Codigos de Humedad que deben conservarse entre días
class FwiMoistureCodes {
  final double ffmc;
  final double dmc;
  final double dc;

  const FwiMoistureCodes ({
    required this.dmc,
    required this.ffmc,
    required this.dc,
  });
}

// Resultado del calculo del sitema FWI.
class FwiDailyResult {
  final FwiMoistureCodes moistureCodes;
  final double isi;
  final double bui;
  final double fwi;

  const FwiDailyResult({
    required this.moistureCodes,
    required this.isi,
    required this.bui,
    required this.fwi,
  });
}