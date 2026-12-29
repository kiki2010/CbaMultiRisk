/*
Fire Result Model
  File Location: lib/risk/fire/models/fire_risk_result.dart

Made by K1K1
*/
import '../fwi_state.dart';

// Clasificación de riesgo final
enum FireRiskLevel {
  low,
  medium,
  high,
}

// Resultado del analisis de cada componente
class FireRiskComponent {
  final String name;
  final double? value;
  final double? normalizedValue;
  final double weight;
  final bool available;

  const FireRiskComponent({
    required this.name,
    this.value,
    this.normalizedValue,
    required this.weight,
    required this.available,
  });
}

// Resultado del motor de riesgo de incendios!
class FireRiskResult {
  final FireRiskLevel level;
  final double score;
  final double? fwi;
  final List<FireRiskComponent> components;
  final double confidence;
  final DateTime evaluatedAtUtc;
  final List<String> warnings;
  final List<String> explanations;

  final FwiState? resumeState;

  const FireRiskResult({
    this.fwi,
    this.resumeState,
    this.warnings = const [],
    this.explanations = const [],
    required this.level,
    required this.score,
    required this.components,
    required this.confidence,
    required this.evaluatedAtUtc,
  });
}