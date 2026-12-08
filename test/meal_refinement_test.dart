import 'dart:io';
import 'dart:ui' as ui;

import 'package:diet_client/core/nutrition/application/nutrition_providers.dart';
import 'package:diet_client/core/presentation/ui_preferences.dart';
import 'package:diet_client/features/meal/presentation/screens/native_meal_detail_screen.dart';
import 'package:diet_client/features/meal/presentation/widgets/meal_photo_widgets.dart';
import 'package:diet_client/features/meal/presentation/widgets/portion_plate_card.dart';
import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'meal_capture_functional_test.dart' show FakeCaptureApi, imageJson;
import 'meal_functional_test.dart' show mealJson;

class _Api extends FakeCaptureApi {
  String status = 'completed', refinement = 'idle';
  String? reason, message;
  double ratio = .4;
  int diners = 1;
  final writes = <List<MealPortionChange>>[];
  @override
  Future<Meal> meal(String id) async {
    final json = mealJson();
    json.addAll({
      'analysisStatus': status,
      'dinersCount': diners,
      'portionRefinementStatus': refinement,
      'portionRefinementMessage': message,
      'analysisReport': {'reasonCode': reason},
    });
    final item = Map<String, dynamic>.from(
      (json['items'] as List).first as Map,
    );
    if (status == 'failed') json['nutrients'] = [];
    json['items'] = status == 'failed'
        ? []
        : [
            {
              ...item,
              'ratioSource': diners > 1 ? 'diners_default' : 'user_adjusted',
              'consumedRatio': ratio,
              'aiConsumedRatio': .75,
            },
            {...item, 'itemId': '2', 'displayName': '米饭'},
          ];
    return Meal.fromJson(json);
  }

  @override
  Future<Meal> patchMealPortions(
    String id,
    List<MealPortionChange> items, {
    int? dinersCount,
  }) {
    writes.add(items);
    ratio = items.single.ratio;
    return meal(id);
  }
}

class _PollingApi extends _Api {
  var kcal = 100;
  int captures = 0, summaries = 0, histories = 0, trends = 0;
  Map<String, dynamic> get day => {
    'localDate': '2026-10-20',
    'updatedAt': '2026-10-20T12:00:00Z',
    'mealCount': 1,
    'mealBreakdown': [],
    'nutrients': [
      {
        'nutrientCode': 'ENERGY_KCAL',
        'nutrientName': '能量',
        'unit': 'kcal',
        'amount': kcal,
      },
    ],
  };

  @override
  Future<CaptureSession> captureSession(String id) {
    captures++;
    return super.captureSession(id);
  }

  @override
  Future<DailySummary> dailySummary(String date) async {
    summaries++;
    return DailySummary.fromJson(day);
  }

  @override
  Future<DailyTrend> dailyTrend(TrendQuery query) async {
    trends++;
    return DailyTrend.fromJson({
      'dateFrom': query.dateFrom,
      'dateTo': query.dateTo,
      'days': [day],
    });
  }

  @override
  Future<MealPage> meals([MealQuery query = defaultMealQuery]) async {
    histories++;
    return MealPage.fromJson({
      'items': [
        {...mealJson(), ...day},
      ],
      'page': 1,
      'pageSize': 20,
      'total': 1,
    });
  }

  List<int> get reads => [captures, summaries, histories, trends];
}

const _screen = ValueKey('refinement-review');
const _output = String.fromEnvironment('PORTION_REVIEW_DIR');

Future<void> snapshot(WidgetTester t, String name) async {
  if (_output.isEmpty) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_screen));
  await t.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_output/$name.png').writeAsBytes(data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<ProviderContainer> _showDetail(
  WidgetTester t,
  _Api api,
  double width,
) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 1100);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  final c = ProviderContainer(
    overrides: [
      nutritionApiProvider.overrideWithValue(api),
      if (api is _PollingApi)
        mealPhotoPresentationEnabledProvider.overrideWithValue(true),
      persistentUiPreferencesProvider.overrideWithValue(false),
    ],
  );
  addTearDown(c.dispose);
  var theme = AppTheme.light;
  if (_output.isNotEmpty && Platform.isWindows) {
    await t.runAsync(() async {
      final font = FontLoader('ReviewCJK')
        ..addFont(
          File('${Platform.environment['WINDIR']}/Fonts/msyh.ttc')
              .readAsBytes()
              .then((b) => ByteData.sublistView(b)),
        );
      await font.load();
      final material = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await material.load();
    });
    theme = theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'ReviewCJK'),
      filledButtonTheme: FilledButtonThemeData(
        style: theme.filledButtonTheme.style?.copyWith(
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontFamily: 'ReviewCJK', fontSize: 14),
          ),
        ),
      ),
    );
  }
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: RepaintBoundary(
        key: _screen,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: const NativeMealDetailScreen(mealId: '9007199254740993'),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 200));
  return c;
}

void main() {
  for (final refinement in [false, true]) {
    testWidgets('轮询终态只刷新一次照片角标和三处营养数据：延伸=$refinement', (t) async {
      final api = _PollingApi()
        ..status = refinement ? 'completed' : 'analysing'
        ..refinement = refinement ? 'analysing' : 'idle'
        ..confirmed.addAll([imageJson('1'), imageJson('2')]);
      final c = await _showDetail(t, api, 390);
      const date = '2026-10-20';
      final summary = dailySummaryProvider(date);
      final history = mealsProvider(defaultMealQuery);
      final trend = dailyTrendProvider((dateFrom: date, dateTo: date));
      c.listen(summary, (_, _) {});
      c.listen(history, (_, _) {});
      c.listen(trend, (_, _) {});
      Future<void> tick() async {
        await t.pump(const Duration(seconds: 3));
        await t.pump();
        await t.pump();
      }

      List<num?> amounts() => [
        c.read(summary).requireValue.nutrients.single.amount,
        c.read(history).requireValue.items.single.nutrients.single.amount,
        c.read(trend).requireValue.days.single.nutrients.single.amount,
      ];
      await tick();
      expect(amounts(), [100, 100, 100]);
      expect(api.reads, [1, 1, 1, 1]);
      expect(find.text('餐后'), findsNothing);
      api.status = 'completed';
      api.refinement = refinement ? 'completed' : 'idle';
      api.kcal = 75;
      api.confirmed[0]['aiDetectedStage'] = 'before_meal';
      api.confirmed[1]['aiDetectedStage'] = 'after_meal';
      await tick();
      await t.pumpAndSettle();
      expect(find.text('餐前'), findsOneWidget);
      expect(find.text('餐后'), findsOneWidget);
      expect(amounts(), [75, 75, 75]);
      expect(api.reads, [2, 2, 2, 2]);
      if (refinement) await snapshot(t, 'phone-photo-stages');
      c.invalidate(mealProvider('9007199254740993'));
      await tick();
      expect(api.reads, [2, 2, 2, 2]);
    });
  }
  testWidgets('多人餐默认方案按菜应用整桌建议，近似比例不重复提示', (t) async {
    final api = _Api()
      ..diners = 3
      ..refinement = 'completed';
    final c = await _showDetail(t, api, 390);
    final apply = find.text('AI 整桌估残 75%，点此应用');
    expect(find.byType(PortionPlateCard), findsNothing);
    await t.ensureVisible(apply);
    await t.pumpAndSettle();
    await snapshot(t, 'phone-shared-suggestion');
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(api.writes.single.single.itemId, '9007199254740994');
    expect(api.writes.single.single.ratio, .75);
    api.ratio = .7501;
    c.invalidate(mealProvider('9007199254740993'));
    await t.pumpAndSettle();
    expect(apply, findsNothing);
  });
  testWidgets('缺少餐前图在原餐补图，其他失败不误用专项提示', (t) async {
    final api = _Api()
      ..status = 'failed'
      ..reason = 'MISSING_BEFORE_MEAL_IMAGE';
    final c = await _showDetail(t, api, 390);
    expect(find.text('补充餐前照片并重新分析'), findsOneWidget);
    expect(find.text('补充图片'), findsNothing);
    await snapshot(t, 'phone-missing-before');
    await t.tap(find.text('补充餐前照片并重新分析'));
    await t.pumpAndSettle();
    expect(find.text('选择照片'), findsOneWidget);
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    api.reason = 'OTHER';
    c.invalidate(mealProvider('9007199254740993'));
    await t.pumpAndSettle();
    expect(find.text('补充餐前照片并重新分析'), findsNothing);
    expect(find.text('补充图片'), findsOneWidget);
  });
  testWidgets('延伸过程中保留报告；无餐后图结束独立轮询并保留详情', (t) async {
    final api = _Api()..refinement = 'analysing';
    await _showDetail(t, api, 1050);
    expect(find.textContaining('原餐食数据不受影响'), findsOneWidget);
    expect(find.text('鱼'), findsOneWidget);
    expect(find.text('补充图片'), findsNothing);
    await snapshot(t, 'wide-refining');
    api.refinement = 'failed';
    api.message = '未检测到餐后照片，原餐食记录保持不变';
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    await t.pumpAndSettle();
    expect(find.text(api.message!), findsOneWidget);
    expect(find.text('鱼'), findsOneWidget);
    expect(find.text('补充图片'), findsOneWidget);
    expect(api.writes, isEmpty);
  });
  for (final plate in [false, true]) {
    testWidgets('手调菜显式应用建议只写一个 ID，其他草稿保持 $plate', (t) async {
      final api = _Api()
        ..refinement = 'completed'
        ..message = '仅提供建议，实际摄入未变';
      final c = await _showDetail(t, api, plate ? 1050 : 390);
      if (plate) {
        await c
            .read(uiPreferencesProvider.notifier)
            .setMealPortionStyle(MealPortionStyle.plate);
        await t.pumpAndSettle();
        for (final label in ['1/4', '1/3', '1/2', '3/4']) {
          expect(find.widgetWithText(ChoiceChip, label), findsWidgets);
        }
        t
            .widget<PortionPlateCard>(find.byType(PortionPlateCard).last)
            .onChange(const MealPortionChange('2', .52, false));
        await t.pumpAndSettle();
      }
      final apply = find.text('AI 餐后建议 75%，点此应用');
      await t.ensureVisible(apply);
      await t.pumpAndSettle();
      await snapshot(t, plate ? 'wide-suggestion' : 'phone-suggestion');
      expect(api.writes, isEmpty);
      await t.tap(apply);
      await t.pumpAndSettle();
      expect(api.writes.single.single.itemId, '9007199254740994');
      expect(api.writes.single.single.ratio, .75);
      expect(apply, findsNothing);
      if (plate) {
        expect(
          t
              .widget<PortionPlateCard>(find.byType(PortionPlateCard).last)
              .change
              .ratio,
          .52,
        );
      }
    });
  }
}
