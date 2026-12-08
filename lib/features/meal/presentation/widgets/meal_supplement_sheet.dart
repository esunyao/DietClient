import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/media/media_coordinator.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/nutrition/application/nutrition_providers.dart';
import '../../../../core/privacy/ai_consent.dart';
import '../../../../core/session/session_controller.dart';
import '../../application/supplement_batch.dart';

Future<void> showMealSupplement(BuildContext context, Meal meal) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      builder: (_) => MealSupplementSheet(meal: meal),
    );

class MealSupplementSheet extends ConsumerStatefulWidget {
  const MealSupplementSheet({super.key, required this.meal});
  final Meal meal;
  @override
  ConsumerState<MealSupplementSheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<MealSupplementSheet> {
  final batch = SupplementBatch();
  final cancel = CancelToken();
  late final int epoch;
  @override
  void initState() {
    super.initState();
    epoch = ref.read(sessionEpochProvider);
  }

  bool busy = false;
  String? error;
  bool get current =>
      mounted && ref.read(sessionEpochProvider) == epoch && !cancel.isCancelled;

  @override
  void dispose() {
    cancel.cancel();
    super.dispose();
  }

  Future<void> action(Future<void> Function() run) async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await run();
    } catch (e) {
      if (current) {
        setState(() => error = '$e');
        if (e is ApiFailure && e.status == 409) {
          ref.read(nutritionManagerProvider).refreshMeal(widget.meal.mealId);
        }
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> pick(ImageSource source) => action(() async {
    final media = ref.read(mediaCoordinatorProvider);
    final policy = await ref.read(capturePolicyProvider.future);
    if (!current) return;
    if (batch.photos.length + widget.meal.images.length >=
        policy.maxImageCount) {
      throw const ApiFailure('已达到本餐照片上限');
    }
    final file = await media.pick(
      purpose: MediaPurpose.meal,
      source: source,
      contextId: 'supplement:${widget.meal.mealId}',
    );
    if (!current || file == null) return;
    final image = await media.inspect(
      file,
      maxBytes: policy.maxFileSizeBytes,
      allowedContentTypes: policy.allowedContentTypes,
    );
    if (current) setState(() => batch.photos.add(SupplementPhoto(image)));
  });

  Future<void> submit() => action(() async {
    final api =
        ref.read(nutritionApiProvider) ?? (throw const ApiFailure('请先登录'));
    final manager = ref.read(aiConsentManagerProvider);
    await batch.submit(
      api,
      widget.meal.mealId,
      cancel,
      manager.requireGranted,
      () {
        if (current) setState(() {});
      },
    );
    if (!mounted || !current) return;
    Navigator.pop(context);
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionEpochProvider, (previous, next) {
      if (next != epoch) {
        cancel.cancel();
        if (mounted) Navigator.pop(context);
      }
    });
    final room = batch.photos.length + widget.meal.images.length < 10;
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && current && batch.photos.any((photo) => photo.confirmed)) {
          ref.read(nutritionManagerProvider).refreshAll();
        }
      },
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('补充图片', style: TextStyle(fontSize: 20)),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              for (final (index, p) in batch.photos.indexed)
                ListTile(
                  leading: Image.memory(
                    p.image.bytes,
                    width: 48,
                    height: 48,
                    cacheWidth: 96,
                    fit: BoxFit.cover,
                  ),
                  title: Text('照片 ${index + 1}'),
                  subtitle: Text(
                    p.confirmed
                        ? '已确认'
                        : p.uploaded
                        ? '等待确认'
                        : '待上传',
                  ),
                  trailing: p.signed != null
                      ? null
                      : IconButton(
                          tooltip: '移除',
                          icon: const Icon(Icons.close),
                          onPressed: busy
                              ? null
                              : () => setState(() => batch.photos.remove(p)),
                        ),
                ),
              Wrap(
                children: [
                  if (defaultTargetPlatform == TargetPlatform.android)
                    TextButton.icon(
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('拍照'),
                      onPressed: busy || !room
                          ? null
                          : () => pick(ImageSource.camera),
                    ),
                  TextButton.icon(
                    icon: const Icon(Icons.photo_library),
                    label: const Text('选择照片'),
                    onPressed: busy || !room
                        ? null
                        : () => pick(ImageSource.gallery),
                  ),
                ],
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton.icon(
                icon: const Icon(Icons.upload),
                label: Text(busy ? '处理中…' : '提交并分析'),
                onPressed: busy || batch.photos.isEmpty ? null : submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
