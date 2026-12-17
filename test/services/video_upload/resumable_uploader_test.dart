// 分段上傳器：分段大小、Content-Range、308／200 處理、查進度解析 Range、錯誤分類、讀檔不超過一段。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/models/video_upload.dart';
import 'package:flutter_application_1/services/video_upload/chunk_source.dart';
import 'package:flutter_application_1/services/video_upload/resumable_uploader.dart';
import 'package:flutter_application_1/services/video_upload/upload_transport.dart';

const _multiple = 256 * 1024;
final _url = Uri.parse(
  'https://storage.googleapis.com/upload/storage/v1/b/x/o?upload_id=abc',
);

/// 記憶體裡的檔案，記下每次讀了哪一段。
class _FakeSource implements ChunkSource {
  @override
  String? get path => null;

  @override
  bool get temporary => false;

  @override
  final int size;
  final reads = <(int, int)>[];
  int closed = 0;

  _FakeSource(this.size);

  @override
  Future<Uint8List> read(int start, int end) async {
    reads.add((start, end));
    return Uint8List(end - start);
  }

  @override
  Future<void> close() async => closed++;

  @override
  Future<void> discard() async {}
}

/// 讀檔一定失敗（檔案被刪或搬走）。
class _BrokenSource extends _FakeSource {
  _BrokenSource(super.size);

  @override
  Future<Uint8List> read(int start, int end) async =>
      throw const FileSystemException('檔案不見了');
}

/// 假的雲端：照 GCS 協定收段，[persistLimit] 可讓某次只持久化部分位元組。
class _FakeGcs {
  final int size;
  int received = 0;
  final requests = <http.Request>[];

  /// 第 n 個上傳段（從 0 起）只收下這麼多位元組。
  final Map<int, int> partial;
  int _chunkIndex = 0;

  _FakeGcs(this.size, {this.partial = const {}});

  MockClient get client => MockClient(handle);

  /// 收一個請求並照 GCS 協定回應（測試可以在前面插入失敗）。
  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    final range = request.headers['Content-Range']!;
    if (range.startsWith('bytes */')) return _status();
    final m = RegExp(r'bytes (\d+)-(\d+)/(\d+)').firstMatch(range)!;
    final start = int.parse(m.group(1)!);
    final end = int.parse(m.group(2)!) + 1;
    expect(start, received, reason: '每段要從雲端已收到的位置開始');
    expect(request.bodyBytes.length, end - start);
    expect(int.parse(m.group(3)!), size);
    final keep = partial[_chunkIndex++];
    received = keep == null ? end : start + keep;
    return _status();
  }

  http.Response _status() {
    if (received >= size) return http.Response('{}', 200);
    return http.Response(
      '',
      308,
      headers: received == 0 ? {} : {'range': 'bytes=0-${received - 1}'},
    );
  }
}

/// 假的送法：一次送完剩下全部、段內回報進度，可設定雲端回不回確認位置。
class _FakeTransport implements UploadTransport {
  final int size;
  int received = 0;
  final sends = <(int, int)>[];
  int queries = 0;

  /// 送完後回 null（像背景送法讀不到 308 的 Range）。
  final bool unknownOffset;

  /// 第 n 次送（從 0 起）雲端只收下這麼多位元組。
  final Map<int, int> partial;

  _FakeTransport(
    this.size, {
    this.unknownOffset = false,
    this.partial = const {},
  });

  @override
  bool get sendsWholeRemainder => true;

  @override
  Future<int?> send(
    int start,
    int end, {
    void Function(int sent)? onProgress,
    void Function()? onPreparing,
  }) async {
    final index = sends.length;
    sends.add((start, end));
    expect(start, received, reason: '要從雲端已收到的位置開始');
    final keep = partial[index] ?? end - start;
    for (var sent = 0; sent < keep; sent += 10) {
      onProgress?.call(sent);
      await Future<void>.delayed(Duration.zero);
    }
    received = start + keep;
    return unknownOffset ? null : received;
  }

  @override
  Future<int> query() async {
    queries++;
    return received;
  }

  @override
  void cancel() {}

  @override
  void close() {}
}

UploadSession _session(int size) =>
    UploadSession(sessionUrl: _url, size: size, chunkMultiple: _multiple);

void main() {
  test('分段上傳：先查進度，每段大小與 Content-Range 正確，完成時關閉', () async {
    final size = _multiple * 5 + 123;
    final gcs = _FakeGcs(size);
    final source = _FakeSource(size);
    final uploader = ResumableUploader(
      _session(size),
      source,
      chunkSize: _multiple * 2,
      client: gcs.client,
    );

    final progress = await uploader.start().toList();

    expect(gcs.requests.map((r) => r.headers['Content-Range']), [
      'bytes */$size',
      'bytes 0-${_multiple * 2 - 1}/$size',
      'bytes ${_multiple * 2}-${_multiple * 4 - 1}/$size',
      'bytes ${_multiple * 4}-${size - 1}/$size',
    ]);
    expect(gcs.requests.every((r) => r.method == 'PUT'), isTrue);
    expect(gcs.requests.first.bodyBytes, isEmpty);
    expect(progress.map((p) => p.sent), [
      0,
      _multiple * 2,
      _multiple * 4,
      size,
    ]);
    expect(progress.last.total, size);
    expect(source.closed, 1);
  });

  test('308 的 Range 比送出的少：下一段從 Range 上界 + 1 接著傳', () async {
    final size = _multiple * 4;
    final gcs = _FakeGcs(size, partial: {0: _multiple});
    final progress = await ResumableUploader(
      _session(size),
      _FakeSource(size),
      chunkSize: _multiple * 2,
      client: gcs.client,
    ).start().toList();

    expect(gcs.requests.map((r) => r.headers['Content-Range']).skip(1), [
      'bytes 0-${_multiple * 2 - 1}/$size',
      'bytes $_multiple-${_multiple * 3 - 1}/$size',
      'bytes ${_multiple * 3}-${size - 1}/$size',
    ]);
    expect(progress.last.sent, size);
  });

  group('自動重試', () {
    const fast = [Duration.zero, Duration.zero, Duration.zero];

    test('網路錯誤、5xx 時送 retrying 進度，查進度後從雲端已收到處接著傳完', () async {
      final size = _multiple * 4;
      // 請求序號：0 查進度、1 第一段、2 第二段（網路錯誤）、3 查進度（503）、4 查進度、5 第二段
      var index = 0;
      final gcs = _FakeGcs(size);
      final client = MockClient((request) async {
        final n = index++;
        if (n == 2) throw http.ClientException('offline');
        if (n == 3) return http.Response('', 503);
        return gcs.handle(request);
      });
      final progress = await ResumableUploader(
        _session(size),
        _FakeSource(size),
        chunkSize: _multiple * 2,
        client: client,
        retryDelays: fast,
      ).start().toList();

      expect(progress, [
        UploadProgress(sent: 0, total: size),
        UploadProgress(sent: _multiple * 2, total: size),
        UploadProgress(sent: _multiple * 2, total: size, retrying: true),
        UploadProgress(sent: _multiple * 2, total: size, retrying: true),
        UploadProgress(sent: _multiple * 2, total: size),
        UploadProgress(sent: size, total: size),
      ]);
      expect(gcs.received, size);
    });

    test('傳成功一段就重新計算重試次數；連續失敗用完才丟 UploadInterrupted', () async {
      final size = _multiple * 3;
      var index = 0;
      final gcs = _FakeGcs(size);
      // 每段之間都連續失敗兩次（上限 3 次），累計 6 次仍傳得完。
      final client = MockClient((request) async {
        final n = index++;
        if (n % 4 == 1 || n % 4 == 2) return http.Response('', 503);
        return gcs.handle(request);
      });
      final progress = await ResumableUploader(
        _session(size),
        _FakeSource(size),
        chunkSize: _multiple,
        client: client,
        retryDelays: fast,
      ).start().toList();
      expect(progress.last.sent, size);
      expect(progress.where((p) => p.retrying), hasLength(6));

      var requests = 0;
      await expectLater(
        ResumableUploader(
          _session(size),
          _FakeSource(size),
          client: MockClient((_) async {
            requests++;
            return http.Response('', 503);
          }),
          retryDelays: fast,
        ).start().where((p) => !p.retrying),
        emitsError(isA<UploadInterrupted>()),
      );
      expect(requests, 4, reason: '第一次＋重試 3 次');
    });

    test('404／410、其他 4xx、讀檔失敗不重試', () async {
      for (final (status, matcher) in [
        (404, isA<UploadSessionExpired>()),
        (400, isA<UploadInterrupted>()),
      ]) {
        var requests = 0;
        await expectLater(
          ResumableUploader(
            _session(100),
            _FakeSource(100),
            client: MockClient((_) async {
              requests++;
              return http.Response('', status);
            }),
            retryDelays: fast,
          ).start(),
          emitsError(matcher),
        );
        expect(requests, 1, reason: '$status 不重試');
      }

      var requests = 0;
      await expectLater(
        ResumableUploader(
          _session(_multiple),
          _BrokenSource(_multiple),
          client: MockClient((_) async {
            requests++;
            return http.Response('', 308);
          }),
          retryDelays: fast,
        ).start(),
        emitsInOrder([
          isA<UploadProgress>(),
          emitsError(isA<UploadInterrupted>()),
        ]),
      );
      expect(requests, 1, reason: '只查了一次進度');
    });

    test('等待重試時 cancel → 立刻安靜結束', () async {
      final uploader = ResumableUploader(
        _session(100),
        _FakeSource(100),
        client: MockClient((_) async => http.Response('', 503)),
        retryDelays: const [Duration(hours: 1)],
        retryWindow: const Duration(days: 1),
      );
      final events = <UploadProgress>[];
      final done = uploader.start().forEach(events.add);
      await pumpEventQueue();
      expect(events.single.retrying, isTrue);
      uploader.cancel();
      await done;
    });

    test('以總時間為限：每次嘗試都要等逾時（不報錯也不回應），從第一次失敗起約 10 分鐘就停', () async {
      var now = DateTime(2026, 10, 14, 9);
      var requests = 0;
      await expectLater(
        ResumableUploader(
          _session(100),
          _FakeSource(100),
          retryDelays: List.filled(100, Duration.zero),
          clock: () => now,
          client: MockClient((_) async {
            requests++;
            now = now.add(const Duration(minutes: 2)); // 等到逾時
            throw TimeoutException('雲端沒有回應');
          }),
        ).start().where((p) => !p.retrying),
        emitsError(isA<UploadInterrupted>()),
      );
      // 第一次失敗在 2 分，之後每 2 分一次；超過 10 分鐘（第 14 分那次）就停。
      expect(requests, 7);
    });
  });

  group('一次送完剩下全部的送法', () {
    test('送完查進度沒有前進 → 當作中斷，退避後重試', () async {
      final transport = _FakeTransport(
        100,
        unknownOffset: true,
        partial: {0: 0},
      );
      final progress = await ResumableUploader(
        _session(100),
        _FakeSource(100),
        transport: transport,
        retryDelays: const [Duration.zero],
      ).start().toList();

      expect(transport.sends, [(0, 100), (0, 100)]);
      expect(progress.where((p) => p.retrying).map((p) => p.sent), [0]);
      expect(progress.last.sent, 100);
    });
  });
}
