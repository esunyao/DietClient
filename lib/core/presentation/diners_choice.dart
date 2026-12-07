import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

class DinersChoice extends StatelessWidget {
  const DinersChoice({super.key, required this.count, required this.onChanged});
  final int count;
  final ValueChanged<int>? onChanged;
  static const quick = [1, 2, 3, 4, 6];
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final n in quick)
        ChoiceChip(
          label: Text('$n 人'),
          selected: count == n,
          selectedColor: AppColors.greenSoft,
          onSelected: onChanged == null ? null : (_) => onChanged!(n),
        ),
      PopupMenuButton<int>(
        enabled: onChanged != null,
        tooltip: '自定义共餐人数',
        onSelected: onChanged,
        itemBuilder: (_) => [
          for (var n = 1; n <= 50; n++)
            PopupMenuItem(value: n, child: Text('$n 人')),
        ],
        child: Chip(
          label: Text(quick.contains(count) ? '自定义' : '$count 人 · 自定义'),
        ),
      ),
    ],
  );
}
