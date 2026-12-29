import 'package:flutter/material.dart';

class LayersSheet<I, R extends num> extends StatefulWidget {
  const LayersSheet({
    super.key,
    required this.indexOptions,
    required this.selectedIndex,
    required this.radiusOptions,
    required this.selectedRadius,
    required this.showIndex,
    required this.showTerrain,
    required this.showRain,
    required this.showCircles,
    required this.onIndexChanged,
    required this.onRadiusChanged,
    required this.onShowIndexChanged,
    required this.onShowTerrainChanged,
    required this.onShowRainChanged,
    required this.onShowCirclesChanged,
  });

  final Map<I, String> indexOptions;
  final I selectedIndex;
  
  final List<R> radiusOptions;
  final R selectedRadius;

  final bool showIndex;
  final bool showTerrain;
  final bool showRain;
  final bool showCircles;

  final ValueChanged<I> onIndexChanged;
  final ValueChanged<R> onRadiusChanged;

  final ValueChanged<bool> onShowIndexChanged;
  final ValueChanged<bool> onShowTerrainChanged;
  final ValueChanged<bool> onShowRainChanged;
  final ValueChanged<bool> onShowCirclesChanged;

  @override
  State<LayersSheet<I, R>> createState() => _LayersSheetState<I, R>();
}

class _LayersSheetState<I, R extends num> extends State<LayersSheet<I, R>> {
  late I _index = widget.selectedIndex;
  late R _radius = widget.selectedRadius;
  late bool _showIndex = widget.showIndex;
  late bool _showTerrain = widget.showTerrain;
  late bool _showRain = widget.showRain;
  late bool _showCircles = widget.showCircles;

  Widget _toggle(String title, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      value: value,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Índice satelital', style: text.titleSmall),
            Wrap(
              spacing: 8,
              children: [
                for (final option in widget.indexOptions.entries)
                  ChoiceChip(
                    label: Text(option.value),
                    selected: option.key == _index,
                    onSelected: (_) {
                      setState(() => _index = option.key);
                      widget.onIndexChanged(option.key);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Radio de estaciones', style: text.titleSmall),
            Wrap(
              spacing: 8,
              children: [
                for (final radius in widget.radiusOptions)
                  ChoiceChip(
                    label: Text('${radius.toStringAsFixed(0)} km'),
                    selected: radius == _radius,
                    onSelected: (_) {
                      setState(() => _radius = radius);
                      widget.onRadiusChanged(radius);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _toggle('Índice satelital', _showIndex, (v) {
              setState(() => _showIndex = v);
              widget.onShowIndexChanged(v);
            }),
            _toggle('Relieve', _showTerrain, (v) {
              setState(() => _showTerrain = v);
              widget.onShowTerrainChanged(v);
            }),
            _toggle('Lluvia', _showRain, (v) {
              setState(() => _showRain = v);
              widget.onShowRainChanged(v);
            }),
            _toggle('Círculos de estaciones', _showCircles, (v) {
              setState(() => _showCircles = v);
              widget.onShowCirclesChanged(v);
            }),
          ],
        ),
      ),
    );
  }
}
