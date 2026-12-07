import 'package:diet_client/core/nutrition/application/nutrition_providers.dart';
import 'package:diet_client/core/presentation/ui_preferences.dart';
import 'package:diet_client/core/presentation/unsaved_form.dart';
import 'package:diet_client/features/meal/application/meal_edit.dart';
import 'package:diet_client/features/meal/application/portion_preview.dart';
import 'package:diet_client/features/meal/presentation/widgets/native_meal_widgets.dart';
import 'package:diet_client/features/meal/presentation/screens/native_meal_detail_screen.dart';
import 'package:diet_client/features/meal/presentation/widgets/portion_plate_card.dart';
import 'package:diet_client/features/meal/presentation/widgets/portion_sheet_panel.dart';
import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'meal_capture_functional_test.dart' show FakeCaptureApi;
import 'meal_functional_test.dart' show mealJson;

class _Api extends FakeCaptureApi {
  final writes = <List<MealPortionChange>>[];
  @override
  Future<Meal> meal(String id) async {
    final json = mealJson();
    final original = Map<String, dynamic>.of(
      (json['items'] as List).first as Map<String, dynamic>,
    );
    original.addAll({
      'consumedRatio': .25,
      'consumedWeightG': 37.5,
      'aiConsumedRatio': .6,
      'baseNutrients': original['nutrients'],
    });
    json['items'] = [
      original,
      {...original, 'itemId': '2', 'displayName': '米饭', 'sequenceNo': 2},
    ];
    return Meal.fromJson(json);
  }

  @override
  Future<Meal> patchMealPortions(
    String id,
    List<MealPortionChange> items, {
    int? dinersCount,
  }) async {
    writes.add(items);
    return meal(id);
  }
}

void main() {
  test('修正始终传整份基准，未给人数为 1，超范围禁止保存', () {
    final json = mealJson();
    final dish = (json['items'] as List).first as Map;
    dish['consumedRatio'] = .25;
    dish['baseNutrients'] = [
      {...(dish['nutrients'] as List).first as Map, 'amount': 400},
    ];
    final meal = Meal.fromJson(json);
    expect(meal.dinersCount, 1);
    final edit = MealItemEdit(original: meal.items.single);
    expect(edit.percent, '25');
    expect(MealItemEdit().percent, '100');
    for (final v in ['50', '150', '100', '0', '300']) {
      edit.percent = v;
      final input = edit.toInput();
      expect(input.nutrients.single.amount, 400);
      expect(input.consumedRatio, double.parse(v) / 100);
    }
    edit.percent = '300.01';
    expect(edit.toInput, throwsFormatException);
  });

  test('按整份预览保留非核心营养与单位，未测量的指标保持未知', () async {
    final meal = await _Api().meal('1');
    final totals = mealPortionNutrients(
      meal,
      (i) => i.sequenceNo == 1 ? 0 : 1.5,
    );
    expect(nutrientAmount(totals, 'ENERGY_KCAL'), 150);
    expect(totals.singleWhere((n) => n.nutrientCode == 'IRON').unit, 'mg');
    expect(nutrientAmount(totals, 'IRON'), 3.75);
    expect(nutrientAmount(totals, 'SODIUM'), isNull);
    expect(samePortionChoice(.3333, 1 / 3), isTrue);
  });

  for (final width in [430.0, 1194.0]) {
    testWidgets('浮层与餐盘切换、键盘、大字号与批量保存 $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 1200);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      final api = _Api();
      final c = ProviderContainer(
        overrides: [
          nutritionApiProvider.overrideWithValue(api),
          persistentUiPreferencesProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 430 ? 1.6 : 1)),
              child: child!,
            ),
            home: const NativeMealDetailScreen(mealId: '9007199254740993'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('实吃 37.50 g / 整份 150 g'), findsWidgets);
      final toggle = find.byType(ActionChip).first;
      await t.ensureVisible(toggle);
      await t.pumpAndSettle();
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(find.byType(PortionSheetPanel), findsOneWidget);
      expect(find.byType(PortionPlateCard), findsNothing);
      final input = find.descendant(
        of: find.byType(PortionSheetPanel),
        matching: find.byType(TextField),
      );
      await t.ensureVisible(input);
      await t.enterText(input, '301');
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.pumpAndSettle();
      expect(find.text('请输入 0% 至 300% 对应的分量'), findsOneWidget);
      await t.enterText(input, '300');
      await t.pumpAndSettle();
      t
          .widget<SwitchListTile>(
            find.descendant(
              of: find.byType(PortionSheetPanel),
              matching: find.byType(SwitchListTile),
            ),
          )
          .onChanged!(true);
      await t.pumpAndSettle();
      final save = find.text('保存分量');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(api.writes.single.single.ratio, 3);
      expect(api.writes.single.single.solo, isTrue);
      await c
          .read(uiPreferencesProvider.notifier)
          .setMealPortionStyle(MealPortionStyle.plate);
      await t.pumpAndSettle();
      expect(find.byType(PortionPlateCard), findsNWidgets(2));
      expect(find.byType(PortionSheetPanel), findsNothing);
      final firstCard = find.byType(PortionPlateCard).first;
      final restore = find.descendant(
        of: firstCard,
        matching: find.text('恢复 AI'),
      );
      await t.ensureVisible(restore);
      await t.tap(restore);
      await t.pumpAndSettle();
      expect(t.widget<PortionPlateCard>(firstCard).change.ratio, .6);
      expect(api.writes, hasLength(1));
      final plateInput = find.descendant(
        of: find.byType(PortionPlateCard).first,
        matching: find.byType(TextField),
      );
      await t.ensureVisible(plateInput);
      await t.pumpAndSettle();
      await t.enterText(plateInput, '301');
      await t.pumpAndSettle();
      expect(find.text('范围 0% 至 300%'), findsOneWidget);
      expect(
        t.widget<AppButton>(find.widgetWithText(AppButton, '保存分量调整')).onPressed,
        isNull,
      );
      final zero = find.widgetWithText(ChoiceChip, '未吃').first;
      await t.ensureVisible(zero);
      await t.pumpAndSettle();
      await t.tap(zero);
      await t.pumpAndSettle();
      expect(api.writes.length, 1);
      expect(t.widget<UnsavedForm>(find.byType(UnsavedForm)).dirty, isTrue);
      final leave = c.read(routeLeaveRegistryProvider).confirm();
      await t.pumpAndSettle();
      await t.tap(find.text('继续编辑'));
      await t.pumpAndSettle();
      expect(await leave, isFalse);
      final more = find.widgetWithText(ChoiceChip, '1.5×').last;
      await t.ensureVisible(more);
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
      final secondCard = find.byType(PortionPlateCard).last;
      t
          .widget<SwitchListTile>(
            find.descendant(
              of: secondCard,
              matching: find.byType(SwitchListTile),
            ),
          )
          .onChanged!(true);
      await t.pumpAndSettle();
      final lists = t
          .widgetList<NativeNutrients>(find.byType(NativeNutrients))
          .toList();
      expect(lists.map((w) => nutrientAmount(w.values, 'ENERGY_KCAL')), [
        150,
        0,
        150,
      ]);
      expect(find.textContaining('保存后更新当日与趋势'), findsOneWidget);
      expect(api.writes.length, 1);
      final confirm = find.text('保存分量调整');
      await t.ensureVisible(confirm);
      await t.pumpAndSettle();
      await t.tap(confirm);
      await t.pumpAndSettle();
      expect(api.writes.length, 2);
      expect(api.writes.last.map((v) => v.ratio), [0, 1.5]);
      expect(api.writes.last.last.solo, isTrue);
      expect(t.widget<UnsavedForm>(find.byType(UnsavedForm)).dirty, isFalse);
      await t.ensureVisible(more);
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
      expect(t.widget<UnsavedForm>(find.byType(UnsavedForm)).dirty, isTrue);
      await c
          .read(uiPreferencesProvider.notifier)
          .setMealPortionStyle(MealPortionStyle.sheet);
      await t.pumpAndSettle();
      expect(find.byType(PortionPlateCard), findsNothing);
      expect(t.widget<UnsavedForm>(find.byType(UnsavedForm)).dirty, isFalse);
      expect(api.writes, hasLength(2));
      expect(t.takeException(), isNull);
    });
  }
}
