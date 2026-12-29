class FireRiskModel {
  // Influencia maxima del satelite = alpha / 2. PROVISORIO, sin validar.
  final double alpha;

  const FireRiskModel({this.alpha = 0.20});

  // Cortes de EFFIS; el tramo entre ellos es interpolacion propia
  double weatherScore(double fwi) {
    if (!fwi.isFinite || fwi < 0) throw ArgumentError('FWI invalido');

    const points = [
      (0.0, 0.0),
      (11.2, 1 / 3),
      (21.3, 2 / 3),
      (38.0, 1.0),
    ];
    for (var i = 1; i < points.length; i++) {
      final (x0, y0) = points[i - 1];
      final (x1, y1) = points[i];
      if (fwi <= x1) return y0 + (y1 - y0) * ((fwi - x0) / (x1 - x0));
    }
    return 1;
  }

  // El satelite solo puede subir el puntaje
  double combine({
    required double weatherScore,
    double? dryness,
    double validFraction = 0,
  }) {
    if (dryness == null) return weatherScore;
    final excess = dryness > 0.5 ? dryness - 0.5 : 0.0;
    return (weatherScore + alpha * validFraction * excess)
        .clamp(0.0, 1.0)
        .toDouble();
  }
}