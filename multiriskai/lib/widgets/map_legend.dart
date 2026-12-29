import 'package:flutter/material.dart';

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
      ? <Color>[Colors.grey, Colors.grey]
      : colors.length == 1
        ? <Color>[colors.first, colors.first]
        : colors;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.labelLarge,),
          const SizedBox(height: 6,),
          Container(
            height: 10,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: scale),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(height: 4,),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(minLabel, style: text.bodySmall,),
              Text(minLabel, style: text.bodySmall,),
            ],
          ),
        ],
      ),
    );
  }
}