import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:diet_auth/diet_auth.dart';
import 'package:diet_client/core/config/api_config.dart';
import 'package:diet_client/core/config/ui_preview_config.dart';
import 'package:diet_client/core/network/api_client.dart';
import 'package:diet_client/core/nutrition/application/nutrition_providers.dart';
import 'package:diet_client/features/meal/application/meal_edit.dart';
import 'package:diet_client/features/meal/presentation/screens/meal_correction_screen.dart';
import 'package:diet_client/features/meal/presentation/screens/meal_detail_screen.dart';
import 'package:diet_client/features/meal/presentation/screens/meal_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Map<String, dynamic> mealJson() => {
  'mealId': '9007199254740993',
  'captureSessionId': '00000000-0000-4000-8000-000000000001',
  'mealType': 'lunch',
  'consumedAt': '2026-10-20T12:00:00+08:00',
  'localDate': '2026-10-20',
  'timezone': 'Asia/Shanghai',
  'notes': '原备注',
  'analysisStatus': 'completed',
  'createdAt': '2026-10-20T04:00:00Z',
  'updatedAt': '2026-10-20T04:00:00Z',
  'nutrients': [
    {
      'nutrientCode': 'ENERGY_KCAL',
      'nutrientName': '能量',
      'unit': 'kcal',
      'amount': 100,
    },
  ],
  'items': [
    {
      'itemId': '9007199254740994',
      'sequenceNo': 1,
      'displayName': '鱼',
      'estimatedWeightG': 150,
      'confidence': .8,
      'dataSource': 'ai',
      'userCorrected': false,
      'notes': '熟重',
      'nutrients': [
        {
          'nutrientCode': 'ENERGY_KCAL',
          'nutrientName': '能量',
          'unit': 'kcal',
          'amount': 100,
        },
        {
          'nutrientCode': 'IRON',
          'nutrientName': '铁',
          'unit': 'mg',
          'amount': 2.5,
        },
      ],
    },
  ],
};

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final FutureOr<ResponseBody> Function(RequestOptions) handler;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _response(Object? data, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode({'code': 200, 'data': data}),
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );
NutriApi _api(_Adapter adapter) => NutriApi(
  ApiClient(
    config: ApiConfig('https://api.test/'),
    session: OidcSession(
      accessToken: 'test',
      tokenType: 'Bearer',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    ),
    isCurrent: () => true,
    onUnauthorized: () {},
    dio: Dio()..httpClientAdapter = adapter,
  ),
);
Future<void> _pump(
  WidgetTester tester,
  Widget page,
  NutriApi api, {
  bool native = true,
}) async {
  final router = GoRouter(
    initialLocation: '/screen',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('已返回')),
        routes: [GoRoute(path: 'screen', builder: (_, _) => page)],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        nutritionApiProvider.overrideWithValue(api),
        nativeNutritionEnabledProvider.overrideWithValue(native),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('补图复用原餐路径与字符串 ID，重新分析接受 202', () async {
    const id = '9007199254740993';
    final adapter = _Adapter((r) {
      if (r.path.endsWith('/presign')) {
        return _response({
          'imageId': id,
          'uploadUrl': 'https://upload.test/i',
          'objectKey': 'test/i',
          'requiredHeaders': {'Content-Type': 'image/png'},
          'expiresInSeconds': 60,
        });
      }
      if (r.path.endsWith('/confirm')) {
        return _response({
          'imageId': id,
          'objectKey': 'test/i',
          'slotNo': 2,
          'contentType': 'image/png',
          'contentLength': 3,
          'createdAt': '2026-01-01T00:00:00Z',
          'status': 'confirmed',
          'uploadRound': 2,
          'aiDetectedStage': null,
        });
      }
      return _response({
        ...mealJson(),
        'portionRefinementStatus': 'queued',
      }, status: 202);
    });
    final api = _api(adapter);
    final cancel = CancelToken();
    final signed = await api.presignMealImage(
      id,
      'meal.png',
      'image/png',
      3,
      cancel,
    );
    final image = await api.confirmMealImage(id, signed.imageId, cancel);
    expect(image.uploadRound, 2);
    expect(image.aiDetectedStage, isNull);
    expect((await api.reanalyzeMeal(id, cancel)).refining, isTrue);
    expect(adapter.requests.map((r) => r.uri.path), [
      '/v1/nutri/meals/$id/images/presign',
      '/v1/nutri/meals/$id/images/$id/confirm',
      '/v1/nutri/meals/$id/reanalyze',
    ]);
    expect(adapter.requests.every((r) => r.method == 'POST'), isTrue);
    await api.patchMealPortions(id, [const MealPortionChange(id, .5, false)]);
    expect(adapter.requests.last.method, 'PATCH');
    expect(adapter.requests.last.uri.path, '/v1/nutri/meals/$id/portions');
  });
  testWidgets('detail polling waits for slow GET before refreshing again', (
    tester,
  ) async {
    final slow = Completer<ResponseBody>();
    var reads = 0;
    final adapter = _Adapter((request) {
      reads++;
      if (reads == 2) return slow.future;
      return _response({
        ...mealJson(),
        'analysisStatus': reads < 4 ? 'queued' : 'completed',
      });
    });
    await _pump(
      tester,
      const MealDetailScreen(mealId: '9007199254740993'),
      _api(adapter),
    );
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(reads, 2);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
    }
    expect(reads, 2);
    slow.complete(
      _response({...mealJson(), 'notes': '慢响应已显示', 'analysisStatus': 'queued'}),
    );
    await tester.pumpAndSettle();
    expect(find.text('慢响应已显示'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(reads, 3);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final finishedReads = reads;
    await tester.pump(const Duration(minutes: 3));
    await tester.pumpAndSettle();
    expect(reads, finishedReads);
  });

  test('item correction preserves IDs, unknown codes and values without scaling by weight', () {
    final original = Meal.fromJson(mealJson());
    final draft = MealItemEdit(original: original.items.single)..weight = '120';
    final payload = draft.toInput().toJson();
    expect(payload['itemId'], '9007199254740994');
    expect(payload['estimatedWeightG'], 120);
    expect(payload['notes'], '熟重');
    expect(payload['nutrients'], [
      {'nutrientCode': 'ENERGY_KCAL', 'amount': 100.0},
      {'nutrientCode': 'IRON', 'amount': 2.5},
    ]);
    draft.weight = '0';
    expect(draft.toInput, throwsFormatException);
    draft.weight = '100001';
    expect(draft.toInput, throwsFormatException);
    draft.weight = '';
    draft.amounts.clear();
    expect(draft.toInput, throwsFormatException);
  });
  testWidgets(
    'metadata failure keeps input; retry sends original timezone and explicit notes then returns',
    (tester) async {
      var fail = true;
      final adapter = _Adapter((r) {
        if (r.method == 'PATCH' && fail) return _response(null, status: 500);
        return _response(mealJson());
      });
      final api = _api(adapter);
      addTearDown(api.close);
      await _pump(
        tester,
        const MealCorrectionScreen(mealId: '9007199254740993'),
        api,
      );
      final notes = find.widgetWithText(TextField, '本餐备注');
      await tester.enterText(notes, '修改后的备注');
      await tester.tap(find.text('保存修正'));
      await tester.pumpAndSettle();
      expect(find.text('修改后的备注'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'PATCH'), hasLength(1));
      fail = false;
      await tester.tap(find.text('保存修正'));
      await tester.pumpAndSettle();
      final patches = adapter.requests
          .where((r) => r.method == 'PATCH')
          .toList();
      expect(patches, hasLength(2));
      expect(patches.last.data, containsPair('notes', '修改后的备注'));
      expect(patches.last.data, containsPair('timezone', 'Asia/Shanghai'));
      expect(find.text('已返回'), findsOneWidget);
    },
  );
  testWidgets('full item replacement keeps unedited nutrients and server IDs', (
    tester,
  ) async {
    final adapter = _Adapter((_) => _response(mealJson()));
    final api = _api(adapter);
    addTearDown(api.close);
    await _pump(
      tester,
      const MealCorrectionScreen(mealId: '9007199254740993'),
      api,
    );
    final weight = find.widgetWithText(TextFormField, '整份可食重量 (g)，未知可留空');
    await tester.ensureVisible(weight);
    await tester.enterText(weight, '120');
    await tester.tap(find.text('保存修正'));
    await tester.pumpAndSettle();
    final put = adapter.requests.singleWhere((r) => r.method == 'PUT');
    final data = put.data as Map;
    expect(data['timezone'], 'Asia/Shanghai');
    expect(data['notes'], '原备注');
    final item = (data['items'] as List).single as Map;
    expect(item['itemId'], '9007199254740994');
    expect(item['estimatedWeightG'], 120);
    expect(
      item['nutrients'],
      equals([
        {'nutrientCode': 'ENERGY_KCAL', 'amount': 100.0},
        {'nutrientCode': 'IRON', 'amount': 2.5},
      ]),
    );
  });
  testWidgets('delete requires confirmation; cancel causes no write', (
    tester,
  ) async {
    final adapter = _Adapter(
      (r) => _response(r.method == 'DELETE' ? null : mealJson()),
    );
    final api = _api(adapter);
    addTearDown(api.close);
    await _pump(
      tester,
      const MealDetailScreen(mealId: '9007199254740993'),
      api,
    );
    await tester.ensureVisible(find.text('删除记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
    await tester.tap(find.text('删除记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.text('已返回'), findsOneWidget);
  });
  testWidgets('history sends required dates, keyword and server pagination', (
    tester,
  ) async {
    final adapter = _Adapter(
      (r) => _response({
        'items': [],
        'page': r.queryParameters['page'],
        'pageSize': 20,
        'total': 42,
      }),
    );
    final api = _api(adapter);
    addTearDown(api.close);
    await _pump(tester, const MealHistoryScreen(), api);
    expect(adapter.requests.single.queryParameters['dateFrom'], isNotNull);
    expect(adapter.requests.single.queryParameters['dateTo'], isNotNull);
    await tester.enterText(find.byType(TextField), '鱼');
    await tester.tap(find.text('应用筛选'));
    await tester.pumpAndSettle();
    expect(adapter.requests.last.queryParameters['q'], '鱼');
    await tester.ensureVisible(find.text('下一页'));
    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(adapter.requests.last.queryParameters['page'], 2);
  });
  testWidgets(
    'native manual create is unsupported and demo branch sends no added calls',
    (tester) async {
      final adapter = _Adapter((_) => throw StateError('unexpected request'));
      final api = _api(adapter);
      addTearDown(api.close);
      await _pump(tester, const MealCorrectionScreen(), api);
      expect(find.textContaining('独立手工新建暂未支持'), findsOneWidget);
      expect(find.textContaining('设计样例'), findsNothing);
      expect(adapter.requests, isEmpty);
      await _pump(tester, const MealHistoryScreen(), api, native: false);
      expect(adapter.requests, isEmpty);
    },
  );
}
