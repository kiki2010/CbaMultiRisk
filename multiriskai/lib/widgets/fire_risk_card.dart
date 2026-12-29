/*
Fire Risk Card
  File location: lib/widgets/fire_risk_card.dart
*/
import 'package:flutter/material.dart';

import '../risk/fire/models/fire_risk_result.dart';
import 'risk_indicator.dart';

class FireRiskCard extends StatelessWidget {
  const FireRiskCard({
    super.key,
    this.result,
    this.loading = false,
    this.mascot,
  });

  final FireRiskResult? result;
  final bool loading;
  final Widget? mascot;

  RiskDisplayLevel? get _level => switch (result?.level) {
        FireRiskLevel.low => RiskDisplayLevel.low,
        FireRiskLevel.medium => RiskDisplayLevel.medium,
        FireRiskLevel.high => RiskDisplayLevel.high,
        null => null,
      };

  bool get _usesSatellite =>
      result?.components
          .any((c) => c.name == 'Sequedad NDMI' && c.available) ??
      false;

  String get _description {
    if (loading) return 'Calculating…';
    final r = result;
    if (r == null) return 'Not enough recent weather data';
    final source = _usesSatellite ? 'weather + satellite' : 'weather only';
    final fwi = r.fwi == null ? '' : 'FWI ${r.fwi!.toStringAsFixed(1)}, ';
    return '$fwi$source. Tap for details';
  }

  void _showDetails(BuildContext context, FireRiskResult r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Fire risk details', style: text.titleMedium),
                const SizedBox(height: 8),
                Text('Score: ${(r.score * 100).round()} / 100'),
                Text('Data coverage: ${(r.confidence * 100).round()} %'),
                const SizedBox(height: 8),
                for (final e in r.explanations) Text(e),
                if (r.warnings.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Warnings', style: text.titleSmall),
                  for (final w in r.warnings)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline),
                      title: Text(w, style: text.bodySmall),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = loading ? null : result;

    return InkWell(
      onTap: r == null ? null : () => _showDetails(context, r),
      child: RiskIndicator(
        title: 'Fire risk',
        icon: Icons.local_fire_department,
        level: loading ? null : _level,
        description: _description,
        mascot: mascot,
      ),
    );
  }
}