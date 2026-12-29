import 'package:flutter/material.dart';

enum RiskDisplayLevel { low, medium, high }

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

  Color get _color {
    switch (level) {
      case RiskDisplayLevel.low:
        return Colors.green.shade700;
      case RiskDisplayLevel.medium:
        return Colors.orange.shade800;
      case RiskDisplayLevel.high:
        return Colors.red.shade700;
      case null:
        return Colors.grey.shade600;
    }
  }

  String get _levelLabel {
    switch (level) {
      case RiskDisplayLevel.low:
        return 'Low Risk';
      case RiskDisplayLevel.medium:
        return 'Medium Risk';
      case RiskDisplayLevel.high:
        return 'High Risk';
      case null:
        return 'No information';
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),

      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: _color.withAlpha(36),
            child: Icon(icon, color: _color, size: 28,),
          ),
          const SizedBox(width: 12,),
          Expanded(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(title, style: text.titleSmall,),
              Text(
                _levelLabel,
                style: text.bodyMedium?.copyWith(
                  color: _color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (description != null)
                Text(description!, style: text.bodySmall,)
            ],
          )),
          const SizedBox(width: 8,),
          SizedBox.square(dimension: 56, child: mascot,)
        ],
      ),
    );
  }
}