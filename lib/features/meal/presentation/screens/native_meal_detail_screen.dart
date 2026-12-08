import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/nutrition/application/analysis_polling.dart';
import '../../../../core/nutrition/application/nutrition_providers.dart';
import '../../../../core/presentation/app_routes.dart';
import '../../../../core/presentation/navigation_manager.dart';
import '../../../../core/presentation/ui_preferences.dart';
import '../../../../core/presentation/unsaved_form.dart';
import '../../../../core/session/session_controller.dart';
import '../widgets/meal_photo_widgets.dart';
import '../widgets/meal_supplement_sheet.dart';
import '../widgets/native_meal_widgets.dart';
import '../widgets/meal_portion_summary_card.dart';
import '../widgets/portion_sheet_panel.dart';
import '../widgets/portion_plate_card.dart';
import '../../application/portion_preview.dart';

/// 原生真实餐食详情页面，负责展示详情、触发重试分析、确认删除和跳转修正页。
class NativeMealDetailScreen extends ConsumerStatefulWidget {
  const NativeMealDetailScreen({super.key, required this.mealId});

  final String mealId;

  @override
  ConsumerState<NativeMealDetailScreen> createState() => _DetailState();
}

class _DetailState extends ConsumerState<NativeMealDetailScreen> {
  bool _busy = false;
  String? _error;
  final _draft = <String, MealPortionChange>{};
  final _invalid = <String>{};
  int? _draftDiners;
  bool get _dirty =>
      _draft.isNotEmpty || _invalid.isNotEmpty || _draftDiners != null;
  void _clearDraft() {
    _draft.clear();
    _invalid.clear();
    _draftDiners = null;
  }

  String _summary(Meal meal) {
    double? consumed;
    final ratios = <double>[];
    for (final item in meal.items) {
      final r = _portion(item).ratio;
      ratios.add(r);
      final base = nutrientAmount(item.baseNutrients, 'ENERGY_KCAL');
      if (base != null) consumed = (consumed ?? 0) + base * r;
    }
    ratios.sort();
    String pct(double r) => '${formatNutrientAmount(r * 100)}%';
    final range = ratios.first == ratios.last
        ? pct(ratios.first)
        : '${pct(ratios.first)}–${pct(ratios.last)}';
    return '${meal.items.length} 道菜 · $range · 实吃 ${formatNutrientAmount(consumed)} kcal';
  }

  MealPortionChange _portion(MealItem item) =>
      _draft[item.itemId] ??
      MealPortionChange(item.itemId, item.consumedRatio, item.isSoloPortion);
  @override
  void didUpdateWidget(NativeMealDetailScreen old) {
    super.didUpdateWidget(old);
    if (old.mealId != widget.mealId) _clearDraft();
  }

  Future<void> _saveBatch(Meal meal) async {
    if (_invalid.isNotEmpty) return;
    final saved = await _save(
      meal,
      _draft.values.toList(),
      diners: _draftDiners,
    );
    if (saved && mounted) setState(_clearDraft);
  }

  Future<bool> _save(
    Meal meal,
    List<MealPortionChange> changes, {
    int? diners,
  }) async {
    if (_busy) return false;
    final epoch = ref.read(sessionEpochProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(nutritionManagerProvider)
          .updateMealPortions(meal.mealId, changes, dinersCount: diners);
      return saved != null;
    } catch (e) {
      if (mounted && ref.read(sessionEpochProvider) == epoch) {
        setState(() => _error = '$e');
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget? _suggestion(Meal meal, MealItem item) {
    final ai = item.aiConsumedRatio;
    final shared = meal.dinersCount > 1;
    if (meal.analysisStatus != 'completed' ||
        meal.portionRefinementStatus != 'completed' ||
        (!shared && item.ratioSource != 'user_adjusted') ||
        ai == null ||
        samePortionChoice(ai, item.consumedRatio)) {
      return null;
    }
    return TextButton.icon(
      onPressed:
          _busy ||
              _draft.containsKey(item.itemId) ||
              _invalid.contains(item.itemId) ||
              _draftDiners != null
          ? null
          : () => _save(meal, [
              MealPortionChange(item.itemId, ai, item.isSoloPortion),
            ]),
      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
      style: TextButton.styleFrom(foregroundColor: AppColors.amberInk),
      label: Text(
        'AI ${shared ? '整桌估残' : '餐后建议'} ${formatNutrientAmount(ai * 100)}%，点此应用',
      ),
    );
  }

  Future<void> _sheet(Meal meal, int index) async {
    final epoch = ref.read(sessionEpochProvider);
    final changes = await showModalBottomSheet<List<MealPortionChange>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => PortionSheetPanel(
        meal: meal,
        initial: index,
        prefs: ref.read(uiPreferencesProvider),
      ),
    );
    if (!mounted ||
        ref.read(sessionEpochProvider) != epoch ||
        changes == null ||
        changes.isEmpty) {
      return;
    }
    await _save(meal, changes);
  }

  Future<void> _diners(Meal meal, int n) async {
    if (n == (_draftDiners ?? meal.dinersCount)) return;
    final epoch = ref.read(sessionEpochProvider);
    final ok = await showAppConfirmDialog(
      context,
      title: '调整为 $n 人共餐？',
      content: '按人数重置共享菜比例，独享菜保持不变。',
      confirmLabel: '调整',
    );
    if (!mounted || !ok || ref.read(sessionEpochProvider) != epoch) return;
    final changes = [
      for (final item in meal.items)
        if (!_portion(item).solo)
          MealPortionChange(
            item.itemId,
            n == 1 ? item.aiConsumedRatio ?? 1 : (10000 / n).round() / 10000,
            false,
          ),
    ];
    if (ref.read(uiPreferencesProvider).mealPortionStyle ==
        MealPortionStyle.plate) {
      setState(() {
        _draftDiners = n == meal.dinersCount ? null : n;
        for (final c in changes) {
          final original = meal.items.firstWhere((i) => i.itemId == c.itemId);
          if (original.consumedRatio == c.ratio &&
              original.isSoloPortion == c.solo) {
            _draft.remove(c.itemId);
          } else {
            _draft[c.itemId] = c;
          }
          _invalid.remove(c.itemId);
        }
      });
    } else {
      await _save(meal, changes, diners: n);
    }
  }

  Future<void> _retry(Meal meal) async {
    if (_busy) return;
    final epoch = ref.read(sessionEpochProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(nutritionManagerProvider).retryMealAnalysis(meal);
    } catch (error) {
      if (mounted && ref.read(sessionEpochProvider) == epoch) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Meal meal) async {
    if (_busy) return;
    final epoch = ref.read(sessionEpochProvider);
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除这餐记录？',
      content: '删除后将更新当日及趋势统计，此操作无法撤销。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted || ref.read(sessionEpochProvider) != epoch) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final deleted = await ref
          .read(nutritionManagerProvider)
          .deleteMeal(meal.mealId, epoch: epoch);
      if (!deleted || !mounted || ref.read(sessionEpochProvider) != epoch) {
        return;
      }
      if (ModalRoute.of(context)?.isCurrent != false) {
        ref
            .read(navigationManagerProvider)
            .returnOrFallback(context, AppRoutes.mealHistory);
      }
    } catch (error) {
      if (mounted && ref.read(sessionEpochProvider) == epoch) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(mealProvider(widget.mealId));
    final meal = result.value;
    final nutrition = ref.read(nutritionManagerProvider);
    final navigation = ref.read(navigationManagerProvider);

    final plate =
        ref.watch(uiPreferencesProvider).mealPortionStyle ==
        MealPortionStyle.plate;
    ref.listen(sessionEpochProvider, (_, _) => setState(_clearDraft));
    ref.listen(uiPreferencesProvider.select((p) => p.mealPortionStyle), (
      previous,
      next,
    ) {
      if (previous != next && _dirty) setState(_clearDraft);
    });
    return UnsavedForm(
      dirty: _dirty,
      busy: _busy,
      fallbackLocation: AppRoutes.mealHistory,
      child: AppPage(
        demoLabel: null,
        title: '餐食详情',
        showBack: true,
        footer: meal == null
            ? null
            : _dirty
            ? AppButton(
                label: '保存分量调整',
                icon: Icons.check,
                onPressed: _busy || _invalid.isNotEmpty
                    ? null
                    : () => _saveBatch(meal),
              )
            : AppButton(
                label: '核对并修正',
                icon: Icons.edit,
                onPressed: _busy
                    ? null
                    : () => navigation.openMealCorrection(context, meal.mealId),
              ),
        children: [
          if (result.isLoading && meal == null)
            const Center(child: CircularProgressIndicator()),
          if (result.hasError)
            NutritionError(
              error:
                  result.error is ApiFailure &&
                      (result.error as ApiFailure).status == 404
                  ? '这条记录不存在或已删除'
                  : result.error!,
              retry: () => nutrition.refreshMeal(widget.mealId),
            ),
          if (_error != null) InfoBanner(text: _error!),
          // 待分析记录交给共享轮询组件；刷新期间保留已有记录继续展示。
          if (meal != null)
            NutritionPolling(
              refreshKey: widget.mealId,
              onRefresh: () => nutrition.refreshMealIfIdle(widget.mealId),
              onSettled: () => nutrition.refreshAnalysisResults(meal),
              pending: analysisPending(meal.analysisStatus) || meal.refining,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MealHeaderCard(meal: meal),
                  if (meal.analysisStatus == 'completed' && meal.refining)
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LinearProgressIndicator(),
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('正在结合新照片估算食用比例，原餐食数据不受影响。'),
                        ),
                      ],
                    )
                  else if (meal.analysisStatus == 'completed' &&
                      const {
                        'failed',
                        'completed',
                      }.contains(meal.portionRefinementStatus) &&
                      meal.portionRefinementMessage != null)
                    InfoBanner(text: meal.portionRefinementMessage!),
                  if (meal.items.isNotEmpty)
                    MealPortionSummaryCard(
                      diners: _draftDiners ?? meal.dinersCount,
                      onChanged: _busy ? null : (n) => _diners(meal, n),
                      summary: _summary(meal),
                    ),
                  if (meal.analysisStatus == 'failed' &&
                      meal.reasonCode == 'MISSING_BEFORE_MEAL_IMAGE')
                    Card(
                      color: AppColors.redSoft,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppLayout.cardRadius,
                        ),
                        side: BorderSide(
                          color: AppColors.red.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '缺少餐前照片，暂时无法估算整份菜品。',
                              style: TextStyle(color: AppColors.red),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _busy || !meal.canSupplement
                                  ? null
                                  : () => showMealSupplement(context, meal),
                              icon: const Icon(Icons.add_a_photo_outlined),
                              label: const Text('补充餐前照片并重新分析'),
                            ),
                            if (meal.images.length >= 10)
                              const Text('本餐照片已达 10 张上限。'),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  // 照片区域与营养分析状态解耦，由照片条内部独立处理加载与重试。
                  MealPhotoStrip(mealId: meal.mealId),
                  if (meal.canSupplement &&
                      !(meal.analysisStatus == 'failed' &&
                          meal.reasonCode == 'MISSING_BEFORE_MEAL_IMAGE'))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () => showMealSupplement(context, meal),
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: const Text('补充图片'),
                      ),
                    ),
                  const SizedBox(height: 16),
                  _MealNutrientSummaryCard(
                    nutrients: plate && _dirty
                        ? mealPortionNutrients(meal, (i) => _portion(i).ratio)
                        : meal.nutrients,
                    preview: plate && _dirty,
                  ),
                  const SizedBox(height: 16),
                  const SectionHeading(title: '菜品与份量'),
                  for (var i = 0; i < meal.items.length; i++)
                    if (plate)
                      PortionPlateCard(
                        key: ValueKey(meal.items[i].itemId),
                        item: meal.items[i],
                        change: _portion(meal.items[i]),
                        suggestion: _suggestion(meal, meal.items[i]),
                        enabled: !_busy,
                        onChange: (v) => setState(() {
                          final item = meal.items[i];
                          if (v == null) {
                            _invalid.add(item.itemId);
                            return;
                          }
                          _invalid.remove(item.itemId);
                          if (v.ratio == item.consumedRatio &&
                              v.solo == item.isSoloPortion) {
                            _draft.remove(item.itemId);
                          } else {
                            _draft[item.itemId] = v;
                          }
                        }),
                      )
                    else
                      _MealItemCard(
                        item: meal.items[i],
                        diners: meal.dinersCount,
                        suggestion: _suggestion(meal, meal.items[i]),
                        onTap: _busy ? null : () => _sheet(meal, i),
                      ),
                  if (meal.analysisStatus == 'failed' &&
                      meal.reasonCode != 'MISSING_BEFORE_MEAL_IMAGE')
                    TextButton(
                      onPressed: _busy ? null : () => _retry(meal),
                      child: Text(_busy ? '正在重试…' : '重新分析（重新核验 AI 同意）'),
                    ),
                  TextButton(
                    onPressed: _busy ? null : () => _delete(meal),
                    child: const Text(
                      '删除记录',
                      style: TextStyle(color: AppColors.red),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MealHeaderCard extends StatelessWidget {
  const _MealHeaderCard({required this.meal});

  final Meal meal;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${meal.localDate} · ${mealTypeLabel(meal.mealType)}',
          style: AppTypography.pageTitle,
        ),
        Text('${meal.consumedAt.toLocal()} · ${meal.timezone}'),
        Text(analysisStatusLabel(meal.analysisStatus)),
        if (meal.notes != null) Text(meal.notes!),
      ],
    ),
  );
}

class _MealNutrientSummaryCard extends StatelessWidget {
  const _MealNutrientSummaryCard({
    required this.nutrients,
    required this.preview,
  });

  final List<NutrientValue> nutrients;
  final bool preview;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(title: '本餐营养'),
        if (preview)
          const Text('当前分量预览，保存后更新当日与趋势。', style: AppTypography.small),
        const SizedBox(height: 12),
        NativeNutrients(values: nutrients),
        const SizedBox(height: 12),
        const Text('缺少指标保持未知；照片估算需核对油、盐及隐藏配料。', style: AppTypography.small),
      ],
    ),
  );
}

class _MealItemCard extends StatelessWidget {
  const _MealItemCard({
    required this.item,
    required this.diners,
    required this.onTap,
    this.suggestion,
  });
  final int diners;
  final VoidCallback? onTap;
  final Widget? suggestion;

  final MealItem item;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.displayName,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Text(
            '实吃 ${formatNutrientAmount(item.consumedWeightG)} g / 整份 ${formatNutrientAmount(item.estimatedWeightG)} g · ${item.dataSource}'
            '${item.userCorrected ? ' · 已人工修正' : ''}',
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          NativeNutrients(values: item.nutrients),
          ActionChip(
            onPressed: onTap,
            backgroundColor: AppColors.greenSoft,
            avatar: const Icon(Icons.expand_more, size: 18),
            label: Text(
              '${formatNutrientAmount(item.consumedRatio * 100)}% · ${switch (item.ratioSource) {
                'diners_default' => '$diners 人默认',
                'ai_before_after' => 'AI 估残',
                'user_adjusted' => '已手调',
                _ => '整份',
              }}',
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          ?suggestion,
          if (item.notes != null) Text(item.notes!),
        ],
      ),
    ),
  );
}
