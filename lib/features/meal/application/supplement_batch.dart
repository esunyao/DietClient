import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../../core/media/media_coordinator.dart';
import '../../../core/network/api_client.dart';
import '../../../core/nutrition/application/nutrition_providers.dart';

class SupplementPhoto {
  SupplementPhoto(this.image);
  final SelectedImage image;
  PresignedImage? signed;
  DateTime? expiresAt;
  bool uploaded = false, confirmed = false;
}

/// 每张图有独立的确认检查点；批次仅在所有图片确认后提交一次。
class SupplementBatch {
  final photos = <SupplementPhoto>[];
  bool running = false, submitted = false;

  Future<void> submit(
    NutriApi api,
    String id,
    CancelToken cancel,
    Future<void> Function() consent,
    void Function() changed,
  ) async {
    if (running || submitted || photos.isEmpty) return;
    running = true;
    void check() {
      if (cancel.isCancelled) throw cancel.cancelError!;
    }

    try {
      await consent();
      for (final p in photos) {
        check();
        if (p.confirmed) continue;
        final image = p.image;
        if (!p.uploaded && p.expiresAt?.isBefore(DateTime.now()) == true) {
          p.signed = null;
        }
        if (p.signed == null) {
          final started = DateTime.now();
          p.signed = await api.presignMealImage(
            id,
            'meal-${const Uuid().v4()}.${image.contentType.split('/').last}',
            image.contentType,
            image.bytes.length,
            cancel,
          );
          p.expiresAt = started.add(
            Duration(seconds: p.signed!.expiresInSeconds),
          );
        }
        check();
        if (!p.uploaded) {
          await api.uploadImage(p.signed!, image.bytes, cancelToken: cancel);
          p.uploaded = true;
        }
        check();
        try {
          await api.confirmMealImage(id, p.signed!.imageId, cancel);
        } on ApiFailure catch (e) {
          if (e.status != 409 && e.code != 409) rethrow;
          check();
          final meal = await api.meal(id);
          check();
          if (!meal.images.any(
            (i) =>
                i.imageId == p.signed!.imageId &&
                i.objectKey == p.signed!.objectKey &&
                i.status == 'confirmed',
          )) {
            rethrow;
          }
        }
        check();
        p.confirmed = true;
        changed();
      }
      await consent();
      check();
      await api.reanalyzeMeal(id, cancel);
      submitted = true;
    } finally {
      running = false;
    }
  }
}
