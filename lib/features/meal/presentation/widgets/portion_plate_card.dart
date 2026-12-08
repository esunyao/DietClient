import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/nutrition/application/nutrition_providers.dart';
import 'portion_plate_painter.dart';
import 'native_meal_widgets.dart';
import '../../application/portion_preview.dart';

class PortionPlateCard extends StatefulWidget {
  const PortionPlateCard({
    super.key,
    required this.item,
    required this.change,
    required this.onChange,
    required this.enabled,
    this.suggestion,
  });
  final MealItem item;
  final MealPortionChange change;
  final void Function(MealPortionChange? value) onChange;
  final bool enabled;
  final Widget? suggestion;
  @override
  State<PortionPlateCard> createState() => _PlateState();
}

class _PlateState extends State<PortionPlateCard> {
  bool pct = true, invalid = false;
  final input = TextEditingController();
  late final focus = FocusNode();
  static const figures = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );
  void sync(double r) {
    input.text = (r * (pct ? 100 : 1))
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'\.?0+$'), '');
  }

  @override
  void initState() {
    super.initState();
    sync(widget.change.ratio);
  }

  @override
  void didUpdateWidget(PortionPlateCard old) {
    super.didUpdateWidget(old);
    if (old.change.ratio != widget.change.ratio && !focus.hasFocus) {
      invalid = false;
      sync(widget.change.ratio);
    }
  }

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void pick(double r, {bool? solo, bool update = true}) {
    setState(() {
      invalid = false;
      if (update) sync(r);
    });
    widget.onChange(
      MealPortionChange(widget.item.itemId, r, solo ?? widget.change.solo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.change.ratio,
        item = widget.item,
        kcal = nutrientAmount(item.baseNutrients, 'ENERGY_KCAL'),
        w = item.estimatedWeightG;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(
                  dimension: 68,
                  child: CustomPaint(
                    painter: PortionPlatePainter(r, item.aiConsumedRatio),
                    child: Center(
                      child: FractionallySizedBox(
                        widthFactor: .52,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            r > 1
                                ? '×${formatNutrientAmount(r)}'
                                : '${(100 * r).round()}%',
                            style: figures.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${formatNutrientAmount(kcal == null ? null : kcal * r)} kcal',
                        style: figures.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '实吃 ${formatNutrientAmount(w == null ? null : w * r)} g / 整份 ${formatNutrientAmount(w)} g',
                        style: figures,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: input,
                        focusNode: focus,
                        enabled: widget.enabled,
                        style: figures,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: '食用比例',
                          errorText: invalid ? '范围 0% 至 300%' : null,
                          suffixIcon: PopupMenuButton<bool>(
                            tooltip: '切换比例单位',
                            onSelected: (v) {
                              setState(() => pct = v);
                              pick(r);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: true, child: Text('%')),
                              PopupMenuItem(value: false, child: Text('×')),
                            ],
                            child: Center(
                              widthFactor: 1,
                              child: Text(pct ? '%' : '×'),
                            ),
                          ),
                        ),
                        onChanged: (s) {
                          final v = double.tryParse(s);
                          final ratio = v == null ? null : v / (pct ? 100 : 1);
                          if (ratio == null ||
                              !ratio.isFinite ||
                              ratio < 0 ||
                              ratio > 3) {
                            setState(() => invalid = true);
                            widget.onChange(null);
                          } else {
                            pick(ratio, update: false);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final entry in const {
                  '未吃': 0.0,
                  '尝一口': .1,
                  '1/4': .25,
                  '1/3': .3333,
                  '1/2': .5,
                  '3/4': .75,
                  '全吃': 1.0,
                  '1.5×': 1.5,
                  '2×': 2.0,
                }.entries)
                  ChoiceChip(
                    label: Text(
                      entry.key,
                      style: figures.copyWith(
                        color: samePortionChoice(entry.value, r)
                            ? Colors.white
                            : AppColors.ink,
                      ),
                    ),
                    selected: samePortionChoice(entry.value, r),
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    onSelected: widget.enabled
                        ? (_) => pick(entry.value)
                        : null,
                  ),
              ],
            ),
            NativeNutrients(values: portionNutrients(item, r)),
            if (widget.suggestion case final suggestion?)
              Align(alignment: Alignment.centerLeft, child: suggestion)
            else if (item.aiConsumedRatio case final ai?)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'AI 估残 ${(ai * 100).round()}%',
                    style: figures.copyWith(color: AppColors.amberInk),
                  ),
                  if (!samePortionChoice(ai, r))
                    TextButton(
                      onPressed: widget.enabled ? () => pick(ai) : null,
                      child: const Text('恢复 AI'),
                    ),
                ],
              ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('我独享此菜'),
                subtitle: const Text('切换共餐人数时保持此菜比例不变'),
                value: widget.change.solo,
                onChanged: widget.enabled ? (v) => pick(r, solo: v) : null,
              ),
            ),
            if (item.notes != null) Text(item.notes!),
          ],
        ),
      ),
    );
  }
}
