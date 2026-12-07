import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/nutrition/application/nutrition_providers.dart';
import '../../../../core/presentation/ui_preferences.dart';
import '../../application/portion_preview.dart';

class PortionSheetPanel extends StatefulWidget {
  const PortionSheetPanel({
    super.key,
    required this.meal,
    required this.initial,
    required this.prefs,
  });
  final Meal meal;
  final int initial;
  final UiPreferences prefs;
  @override
  State<PortionSheetPanel> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<PortionSheetPanel> {
  late int index = widget.initial;
  final changes = <String, MealPortionChange>{};
  final input = TextEditingController();
  String unit = '%';
  String? error;
  MealItem get item => widget.meal.items[index];
  MealPortionChange get current =>
      changes[item.itemId] ??
      MealPortionChange(item.itemId, item.consumedRatio, item.isSoloPortion);
  double get factor => unit == '%'
      ? 100
      : unit == 'g'
      ? item.estimatedWeightG!
      : 1;
  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void sync() {
    if (unit == 'g' && item.estimatedWeightG == null) unit = '%';
    input.text = (current.ratio * factor)
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'\.?0+$'), '');
  }

  void change(double ratio, bool solo, {bool write = true}) => setState(() {
    changes[item.itemId] = MealPortionChange(item.itemId, ratio, solo);
    error = null;
    if (write) sync();
  });
  void page(int offset) => setState(() {
    index += offset;
    sync();
  });
  @override
  Widget build(BuildContext context) {
    final r = current.ratio;
    final kcal = nutrientAmount(item.baseNutrients, 'ENERGY_KCAL');
    final weight = item.estimatedWeightG;
    final ai = item.aiConsumedRatio;
    const figures = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: GlassSurface(
          mode: widget.prefs.glassMode,
          reduceTransparency: widget.prefs.reduceTransparency,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.displayName,
                        style: AppTypography.pageTitle,
                      ),
                    ),
                    IconButton(
                      tooltip: '上一道',
                      onPressed: error == null && index > 0
                          ? () => page(-1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: '下一道',
                      onPressed:
                          error == null && index + 1 < widget.meal.items.length
                          ? () => page(1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Text(
                  '实吃 ${formatNutrientAmount(kcal == null ? null : kcal * r)} kcal · ${formatNutrientAmount(weight == null ? null : weight * r)} g',
                  style: figures.copyWith(
                    color: AppColors.primary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '整份 ${formatNutrientAmount(kcal)} kcal · ${formatNutrientAmount(weight)} g',
                  style: figures,
                ),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Slider(
                      value: r.clamp(0, 1),
                      divisions: 100,
                      activeColor: AppColors.primary,
                      label: '${(r * 100).round()}%',
                      onChanged: (v) => change(v, current.solo),
                    ),
                    if (ai != null)
                      Positioned.fill(
                        left: 24,
                        right: 24,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(ai * 2 - 1, 0),
                            child: Container(
                              width: 2,
                              height: 13,
                              color: AppColors.amberInk,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final v in [0, 25, 50, 75, 100])
                      Text('$v%', style: figures),
                  ],
                ),
                if (r > 1)
                  const Text(
                    '加份生效中',
                    style: TextStyle(color: AppColors.primary),
                  ),
                if (ai != null && !samePortionChoice(ai, r))
                  TextButton(
                    onPressed: () => change(ai, current.solo),
                    child: Text('恢复 AI 估算 ${(ai * 100).round()}%'),
                  ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final v in [0, 25, 50, 75, 100, 150, 200])
                      ChoiceChip(
                        label: Text('$v%', style: figures),
                        selected: samePortionChoice(r, v / 100),
                        onSelected: (_) => change(v / 100, current.solo),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final u in ['%', '×', if (weight != null) 'g'])
                      ChoiceChip(
                        label: Text(u),
                        selected: unit == u,
                        onSelected: (_) => setState(() {
                          unit = u;
                          error = null;
                          sync();
                        }),
                      ),
                  ],
                ),
                TextField(
                  controller: input,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: figures,
                  decoration: InputDecoration(
                    labelText: '精确分量 ($unit)',
                    errorText: error,
                  ),
                  onChanged: (s) {
                    final v = double.tryParse(s);
                    final ratio = v == null ? null : v / factor;
                    if (ratio == null ||
                        !ratio.isFinite ||
                        ratio < 0 ||
                        ratio > 3) {
                      setState(() => error = '请输入 0% 至 300% 对应的分量');
                      return;
                    }
                    change(ratio, current.solo, write: false);
                  },
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('我独享此菜'),
                    subtitle: const Text('切换共餐人数时保持此菜比例不变'),
                    value: current.solo,
                    onChanged: error == null ? (v) => change(r, v) : null,
                  ),
                ),
                FilledButton(
                  onPressed: error == null
                      ? () => Navigator.pop(context, changes.values.toList())
                      : null,
                  child: const Text('保存分量'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
