import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:diet_client/core/media/media_coordinator.dart';
import 'package:diet_client/core/network/api_client.dart';
import 'package:diet_client/core/nutrition/application/nutrition_providers.dart';
import 'package:diet_client/features/meal/application/supplement_batch.dart';

import 'meal_capture_functional_test.dart' show FakeCaptureApi, imageJson;
import 'meal_functional_test.dart' show mealJson;

class _Api extends FakeCaptureApi {
  @override
  Future<PresignedImage> presignMealImage(
    String id,
    String name,
    String type,
    int length,
    CancelToken cancel,
  ) {
    expect(id, '12');
    return presignImage(
      id,
      fileName: name,
      contentType: type,
      contentLength: length,
    );
  }

  @override
  Future<CaptureImage> confirmMealImage(
    String id,
    String imageId,
    CancelToken cancel,
  ) async {
    if (lostAck && confirmed.isNotEmpty) {
      throw const ApiFailure('已确认', status: 409);
    }
    final saved = await confirmImage(id, imageId);
    if (lostAck) throw const ApiFailure('连接中断');
    return saved;
  }

  bool lostAck = false;
  @override
  Future<Meal> meal(String id) async =>
      Meal.fromJson({...mealJson(), 'images': confirmed});
  bool conflict = false;
  @override
  Future<Meal> reanalyzeMeal(String id, CancelToken cancel) async {
    calls.add('reanalyze:$id');
    if (conflict) throw const ApiFailure('已有进行中的分析', status: 409);
    return Meal.fromJson(mealJson());
  }
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  SupplementPhoto photo() => SupplementPhoto(
    SelectedImage(
      file: XFile.fromData(bytes),
      bytes: bytes,
      contentType: 'image/png',
    ),
  );
  test('第二张确认失败后续传，不重复 PUT，成功批次只请求一次分析', () async {
    final api = _Api()..failConfirmId = '2';
    final batch = SupplementBatch()..photos.addAll([photo(), photo()]);
    Future<void> send() =>
        batch.submit(api, '12', CancelToken(), () async {}, () {});
    await expectLater(send(), throwsA(isA<ApiFailure>()));
    await send();
    await send();
    expect(api.calls, [
      'presign:1',
      'put:1',
      'confirm:1',
      'presign:2',
      'put:2',
      'confirm:2',
      'confirm:2',
      'reanalyze:12',
    ]);
  });
  test('确认回包丢失后核对服务端图片，既不重复上传也不丢掉整批', () async {
    final api = _Api()..lostAck = true;
    final batch = SupplementBatch()..photos.add(photo());
    Future<void> send() =>
        batch.submit(api, '12', CancelToken(), () async {}, () {});
    await expectLater(send(), throwsA(isA<ApiFailure>()));
    await send();
    expect(api.calls, ['presign:1', 'put:1', 'confirm:1', 'reanalyze:12']);
  });
  test('上传期间重复点击和会话取消不确认、不调度', () async {
    final api = _Api()..putWait = Completer();
    final batch = SupplementBatch()..photos.add(photo());
    final cancel = CancelToken();
    Future<void> send() => batch.submit(api, '12', cancel, () async {}, () {});
    final first = send();
    await send();
    await Future<void>.delayed(Duration.zero);
    cancel.cancel();
    api.putWait!.complete();
    await expectLater(first, throwsA(isA<DioException>()));
    expect(api.calls, ['presign:1', 'put:1']);
  });
  test('拒绝授权不上传；调度 409 后仍保留确认点', () async {
    final api = _Api()..conflict = true;
    final batch = SupplementBatch()..photos.add(photo());
    await expectLater(
      batch.submit(
        api,
        '12',
        CancelToken(),
        () async => throw StateError('denied'),
        () {},
      ),
      throwsStateError,
    );
    expect(api.calls, isEmpty);
    await expectLater(
      batch.submit(api, '12', CancelToken(), () async {}, () {}),
      throwsA(isA<ApiFailure>()),
    );
    expect(batch.photos.single.confirmed, isTrue);
    expect(batch.submitted, isFalse);
  });
  test('原餐最多十张，旧响应兼容，上传批次不是图像阶段', () {
    final old = Meal.fromJson(mealJson());
    expect(old.refining, isFalse);
    final data = mealJson()..['analysisStatus'] = 'failed';
    data['images'] = List.generate(
      10,
      (i) => {...imageJson('${i + 1}'), 'uploadRound': 2},
    );
    final full = Meal.fromJson(data);
    expect(full.canSupplement, isFalse);
    expect(full.images.last.aiDetectedStage, isNull);
  });
}
