import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_application_1/services/video_upload/background_upload_transport.dart';
import 'package:flutter_application_1/services/video_upload/upload_transport.dart';

final _url = Uri.parse('https://storage.googleapis.com/upload/session-1');
const _prefix = 'admin-video-7-';

class _FakeEngine implements BackgroundUploadEngine {
  bool supported = true;
  bool copies = false;
  int? free;
  bool accept = true;

  final _events = StreamController<BackgroundEvent>.broadcast(sync: true);
  final puts = <BackgroundPut>[];
  final cancelled = <String>[];

  /// 系統裡還在跑的 task（含上一次 App 程序留下的）。
  final active = <String>{};

  /// 取消時送出 canceled 事件。
  bool reportCancel = true;

  @override
  Future<bool> get available async => supported;

  @override
  bool get copiesPartialFile => copies;

  @override
  Future<int?> freeBytes() async => free;

  @override
  Stream<BackgroundEvent> get events => _events.stream;

  @override
  Future<bool> enqueue(BackgroundPut put) async {
    puts.add(put);
    if (accept) active.add(put.taskId);
    return accept;
  }

  @override
  Future<List<String>> activeTaskIds(String prefix) async => [
    for (final id in active)
      if (id.startsWith(prefix)) id,
  ];

  @override
  Future<void> cancel(String taskId) async {
    cancelled.add(taskId);
    if (active.remove(taskId) && reportCancel) {
      scheduleMicrotask(
        () =>
            emit(BackgroundEvent.status(taskId, BackgroundTaskStatus.canceled)),
      );
    }
  }

  void emit(BackgroundEvent event) {
    if (event.finished) active.remove(event.taskId);
    _events.add(event);
  }

  String get lastId => puts.last.taskId;
}

class _FakeHttp implements UploadTransport {
  int offset = 0;
  int queries = 0;
  final sends = <(int, int)>[];
  bool cancelled = false;

  @override
  bool get sendsWholeRemainder => false;

  @override
  Future<int> query() async {
    queries++;
    return offset;
  }

  @override
  Future<int?> send(
    int start,
    int end, {
    void Function(int sent)? onProgress,
    void Function()? onPreparing,
  }) async {
    sends.add((start, end));
    return offset = end;
  }

  @override
  void cancel() => cancelled = true;

  @override
  void close() {}
}

class _Harness {
  final engine = _FakeEngine();
  final httpTransport = _FakeHttp();
  final foreground = ValueNotifier(true);
  late final transport = BackgroundUploadTransport(
    engine: engine,
    sessionUrl: _url,
    total: 1000,
    filePath: '/cache/admin_video_uploads/a.mp4',
    taskPrefix: _prefix,
    displayName: '族語影片',
    contentType: 'video/mp4',
    foreground: foreground,
    http: httpTransport,
    fallbackChunkSize: 300,
    cancelWait: const Duration(milliseconds: 50),
    requeueRecheck: const Duration(milliseconds: 20),
  );
}

Future<void> _settle() => pumpEventQueue();

void main() {
  test('從斷點送：帶 Range 指定檔案範圍', () async {
    final h = _Harness();
    final result = h.transport.send(256, 1000);
    await _settle();

    expect(h.engine.puts.single.headers['Content-Range'], 'bytes 256-999/1000');
    expect(h.engine.puts.single.headers['Range'], 'bytes=256-999');
    h.engine.emit(
      BackgroundEvent.status(h.engine.lastId, BackgroundTaskStatus.complete),
    );
    expect(await result, 1000);
  });

  group('結果', () {
    Future<Object?> failWith(BackgroundEvent Function(String id) event) async {
      final h = _Harness();
      final result = h.transport.send(0, 1000);
      await _settle();
      h.engine.emit(event(h.engine.lastId));
      try {
        await result;
        return null;
      } catch (e) {
        return e;
      }
    }

    bool retryable(Object? e) =>
        e is UploadInterrupted && e.cause is http.ClientException;

    test('308（沒送完）、5xx、連線錯誤 → 可重試的中斷', () async {
      for (final status in [308, 503, null]) {
        final e = await failWith(
          (id) => BackgroundEvent.status(
            id,
            BackgroundTaskStatus.failed,
            httpStatus: status,
          ),
        );
        expect(retryable(e), isTrue, reason: '$status');
      }
    });

    test('404／410 → 工作階段失效；其他 4xx → 帶狀態碼的中斷', () async {
      expect(
        await failWith(
          (id) => BackgroundEvent.status(id, BackgroundTaskStatus.notFound),
        ),
        isA<UploadSessionExpired>(),
      );
      expect(
        await failWith(
          (id) => BackgroundEvent.status(
            id,
            BackgroundTaskStatus.failed,
            httpStatus: 410,
          ),
        ),
        isA<UploadSessionExpired>(),
      );
      final e = await failWith(
        (id) => BackgroundEvent.status(
          id,
          BackgroundTaskStatus.failed,
          httpStatus: 400,
        ),
      );
      expect(e, isA<UploadInterrupted>());
      expect((e as UploadInterrupted).statusCode, 400);
    });
  });

  group('只在前景排程', () {
    test('App 在背景時，查進度與排 task 都等回到前景才做', () async {
      final h = _Harness()..foreground.value = false;
      final query = h.transport.query();
      await _settle();
      expect(h.httpTransport.queries, 0);

      h.foreground.value = true;
      expect(await query, 0);
      expect(h.httpTransport.queries, 1);

      h.foreground.value = false;
      final send = h.transport.send(0, 1000);
      await _settle();
      expect(h.engine.puts, isEmpty);

      h.foreground.value = true;
      await _settle();
      expect(h.engine.puts, hasLength(1));
      h.engine.emit(
        BackgroundEvent.status(h.engine.lastId, BackgroundTaskStatus.complete),
      );
      expect(await send, 1000);
    });

    test('背景中傳完：直接回報完成', () async {
      final h = _Harness();
      final result = h.transport.send(0, 1000);
      await _settle();
      h.foreground.value = false;
      h.engine.emit(
        BackgroundEvent.status(h.engine.lastId, BackgroundTaskStatus.complete),
      );
      expect(await result, 1000);
    });
  });

  group('一支影片同時只有一個 task', () {
    test('查進度前先取消殘留的 task 並等它結束', () async {
      final h = _Harness();
      h.engine.active.addAll(['${_prefix}111', 'admin-video-8-222']);
      await h.transport.query();

      expect(h.engine.cancelled, ['${_prefix}111']);
      expect(h.engine.active, {'admin-video-8-222'});
    });

    test('cancel：取消進行中的 task', () async {
      final h = _Harness();
      final result = h.transport.send(0, 1000);
      await _settle();
      h.transport.cancel();
      await expectLater(result, throwsA(isA<UploadInterrupted>()));
      expect(h.engine.cancelled, [h.engine.puts.single.taskId]);
    });
  });

  group('iOS 從斷點續傳要複製剩下的部分', () {
    test('空間不夠（剩下的大小加 200MB）→ 丟 UploadStorageInsufficient，不排 task', () async {
      final h = _Harness()
        ..engine.copies = true
        ..engine.free = 744 + BackgroundUploadTransport.copyHeadroom - 1;
      await expectLater(
        h.transport.send(256, 1000),
        throwsA(
          isA<UploadStorageInsufficient>().having(
            (e) => e.requiredBytes,
            'requiredBytes',
            744 + BackgroundUploadTransport.copyHeadroom,
          ),
        ),
      );
      expect(h.engine.puts, isEmpty);
    });
  });
}
