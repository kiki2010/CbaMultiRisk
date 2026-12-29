/*
Fire Risk Classifier
  File Location: lib/risk/fire/fire_risk_classifier.dart
*/
import 'models/fire_risk_result.dart';

class FireRiskClassifier {
  const FireRiskClassifier();

  FireRiskLevel classify(double score) {
    if (!score.isFinite || score < 0 || score > 1) {
      throw ArgumentError('Puntaje fuera de rango');
    }
    if (score < 1 / 3) return FireRiskLevel.low;
    if (score < 2 / 3) return FireRiskLevel.medium;
    return FireRiskLevel.high;
  }
}