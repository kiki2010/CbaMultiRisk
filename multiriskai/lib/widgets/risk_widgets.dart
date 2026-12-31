/*
Risk Widget
MADE BY KIKI
31 / 12 / 2026
*/

import 'package:flutter/material.dart';
import '../risk/fire/models/fire_risk_result.dart';

enum RiskDisplayLevel {
  low,
  medium,
  high
}

class RiskIndicator extends StatelessWidget {
  const RiskIndicator({
    super.key,
    required this.title,
    required this.icon,
    this.level,
    this.description,
    this.mascot,
  });

  final String title;
  final IconData icon;
  final RiskDisplayLevel? level;
  final String? description;
  final Widget? mascot;

  Color get _color => switch (level) {
        RiskDisplayLevel.low => const Color(0xFF2D8A6E),
        RiskDisplayLevel.medium => Colors.orange.shade800,
        RiskDisplayLevel.high => Colors.red.shade700,
        null => const Color(0xFF146C7E),
      };

  String get _levelLabel => switch (level) {
        RiskDisplayLevel.low => 'Low',
        RiskDisplayLevel.medium => 'Medium',
        RiskDisplayLevel.high => 'High',
        null => 'No Data',
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: _color.withAlpha(32),
              shape: BoxShape.circle,
              border: Border.all(color: _color.withAlpha(110), width: 1.5),
            ),
            child: Icon(icon, color: _color, size: 36),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.titleSmall?.copyWith(
                    color: const Color(0xFF0B3C49),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _levelLabel,
                  style: text.titleMedium?.copyWith(
                    color: _color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (description != null)
                  Text(description!, style: text.bodySmall),
              ],
            ),
          ),
          if (mascot != null) ...[
            const SizedBox(width: 8),
            SizedBox.square(dimension: 48, child: mascot),
          ],
        ],
      ),
    );
  }
}

class FireRiskCard extends StatelessWidget {
  const FireRiskCard({super.key, this.result, this.loading = false});

  final FireRiskResult? result;
  final bool loading;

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
    if (loading) return 'Calculating...';
    final r = result;
    if (r == null) return 'Recent meteorological data is missing.';
    final source = _usesSatellite ? 'Weather + satellite' : 'Weather';
    final fwi = r.fwi == null ? '' : 'FWI ${r.fwi!.toStringAsFixed(1)} · ';
    return '$fwi$source.';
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
                Text('Detalle de riesgo de incendio', style: text.titleMedium),
                const SizedBox(height: 8),
                Text('Puntaje: ${(r.score * 100).round()} / 100'),
                Text('Cobertura de datos: ${(r.confidence * 100).round()} %'),
                const SizedBox(height: 8),
                for (final e in r.explanations) Text(e),
                if (r.warnings.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Advertencias', style: text.titleSmall),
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
        title: 'Riesgo de incendio',
        icon: Icons.local_fire_department,
        level: loading ? null : _level,
        description: _description,
      ),
    );
  }
}

class MapLegend extends StatelessWidget {
  const MapLegend({
    super.key,
    required this.title,
    required this.minLabel,
    required this.maxLabel,
    required this.colors,
  });

  final String title;
  final String minLabel;
  final String maxLabel;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scale = colors.isEmpty
        ? const [Colors.grey, Colors.grey]
        : colors.length == 1
            ? [colors.first, colors.first]
            : colors;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.labelLarge),
          const SizedBox(height: 4),
          Container(
            height: 8,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: scale),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(minLabel, style: text.bodySmall),
              Text(maxLabel, style: text.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

class WeatherItem {
  const WeatherItem({
    required this.icon,
    required this.label,
    this.value,
    this.unit,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String? unit;
}

class WeatherStrip extends StatelessWidget {
  const WeatherStrip({super.key, required this.items});

  final List<WeatherItem> items;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final item in items) _WeatherCard(item: item)],
        ),
      ),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.item});

  final WeatherItem item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final value = item.value;
    final shown = value == null
        ? '—'
        : item.unit == null
            ? value
            : '$value ${item.unit}';

    return SizedBox(
      width: 110,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(item.icon, color: const Color(0xFF146C7E)),
              const SizedBox(height: 4),
              Text(item.label,
                  style: text.bodySmall, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(
                shown,
                style: text.titleMedium?.copyWith(
                  color: const Color(0xFF0B3C49),
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                semanticsLabel: value == null ? 'Sin datos' : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}