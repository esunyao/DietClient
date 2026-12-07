import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/presentation/diners_choice.dart';

class MealPortionSummaryCard extends StatelessWidget {
  const MealPortionSummaryCard({
    super.key,
    required this.diners,
    required this.onChanged,
    required this.summary,
  });
  final int diners;
  final String summary;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(title: '用餐分量'),
        Text(
          '$diners 人共餐 · $summary',
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 8),
        DinersChoice(count: diners, onChanged: onChanged),
      ],
    ),
  );
}
