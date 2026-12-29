import 'package:flutter/material.dart';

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
      width: 112,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(item.icon),
              const SizedBox(height: 4),
              Text(item.label,
                  style: text.bodySmall, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(shown,
                  style: text.titleMedium,
                  textAlign: TextAlign.center,
                  semanticsLabel: value == null ? 'Sin datos' : null),
            ],
          ),
        ),
      ),
    );
  }
}
