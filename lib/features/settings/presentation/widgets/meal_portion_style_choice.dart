import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/presentation/ui_preferences.dart';

class MealPortionStyleChoice extends StatelessWidget {
  const MealPortionStyleChoice({
    super.key,
    required this.selected,
    required this.onSelect,
  });
  final MealPortionStyle selected;
  final ValueChanged<MealPortionStyle>? onSelect;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(title: '餐食分量显示方式'),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final style in MealPortionStyle.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Semantics(
                    selected: selected == style,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: selected == style
                            ? AppColors.greenSoft
                            : AppColors.surface,
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                      ),
                      onPressed: onSelect == null
                          ? null
                          : () => onSelect!(style),
                      child: Column(
                        children: [
                          Icon(
                            style == MealPortionStyle.sheet
                                ? Icons.tune
                                : Icons.pie_chart_outline,
                            size: 32,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            style == MealPortionStyle.sheet ? '精简浮层' : '视觉餐盘',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
