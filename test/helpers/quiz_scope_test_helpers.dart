// 測驗範圍改版（docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md）驗收測試的共用樣板。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';

import 'fixtures.dart';
import 'flow_test_helpers.dart';
import 'widget_test_helpers.dart';

typedef ApiCall = ({String method, String path, Object? body});

/// 依 path 分派假回應並記下每次請求。值是 `List` 時依呼叫順序取用（最後一個重複使用），
/// 是 [http.Response] 時原樣回，其餘當 JSON body 回 200。
List<ApiCall> installRecordingApi(Map<String, Object> routes) {
  final calls = <ApiCall>[];
  ApiClient.httpClient = MockClient((request) async {
    final path = request.url.path;
    calls.add((
      method: request.method,
      path: path,
      body: request.body.isEmpty ? null : jsonDecode(request.body),
    ));
    if (!routes.containsKey(path)) {
      fail('測試沒有為 $path 準備假回應（${request.method} ${request.url}）');
    }
    var route = routes[path]!;
    if (route is List) {
      final seen = calls.where((c) => c.path == path).length;
      route = route[(seen - 1).clamp(0, route.length - 1)] as Object;
    }
    return route is http.Response ? route : jsonResponse(route);
  });
  return calls;
}

List<Object?> bodiesOf(List<ApiCall> calls, String path) => [
  for (final c in calls)
    if (c.path == path) c.body,
];

Map<String, dynamic> meJson() => {
  ...loadFixtureMap('get_api_me.json'),
  'quiz_suggested_level': null,
  'listening_suggested_level': null,
};

Map<String, dynamic> levelJson(String name, int words, int sentences) => {
  'code': name,
  'label': name,
  'available_words': words,
  'available_sentences': sentences,
};

Map<String, dynamic> historyJson([
  List<Map<String, dynamic>> records = const [],
]) => {
  'records': records,
  'page_info': {'next_cursor': null, 'has_more': false},
};

Map<String, dynamic> historyRecordJson({
  String type = 'quiz',
  String status = 'completed',
  String level = '初級',
  String scope = 'word',
  String scopeLabel = '單字',
  String sessionId = 'session-1',
}) => {
  'type': type,
  'type_label': type == 'quiz' ? '單字學習' : '聽力測驗',
  'session_id': sessionId,
  'status': status,
  'status_label': status == 'completed' ? '已完成' : '進行中',
  'level': level,
  'scope': scope,
  'scope_label': scopeLabel,
  'score': status == 'completed' ? 8 : null,
  'answered_count': status == 'completed' ? 10 : 3,
  'total_questions': 10,
  'started_at': '2026-09-17T11:15:59.658Z',
  'last_active_at': '2026-09-17T11:16:07.243Z',
  'completed_at': status == 'completed' ? '2026-09-17T11:16:07.670Z' : null,
};

Future<void> settle(WidgetTester tester, {int times = 10}) =>
    pumpFrames(tester, times: times);

/// 先確認要點的目標剛好一個，失敗時停在斷言而不是 tap 的內部錯誤。
Future<void> tapOne(WidgetTester tester, Finder finder, String what) async {
  expect(finder, findsOneWidget, reason: '找不到要點的「$what」');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) =>
    tapOne(tester, find.text(text), text);

// ── 插圖 ──────────────────────────────────────────────────────────────────────

String? _networkUrl(Widget widget) {
  if (widget is! Image) return null;
  var provider = widget.image;
  if (provider is ResizeImage) provider = provider.imageProvider;
  return provider is NetworkImage ? provider.url : null;
}

Finder networkImage(String url) => find.byWidgetPredicate(
  (widget) => _networkUrl(widget) == url,
  description: 'Image.network($url)',
);

/// 畫面上所有走網路的插圖。
Finder get anyNetworkImage => find.byWidgetPredicate(
  (widget) => _networkUrl(widget) != null,
  description: '任一 Image.network',
);

/// 在 [body] 執行期間讓 `Image.network` 拿到假回應：[status] 200 回一張
/// 200×800 的直式 PNG（原尺寸一定超過任何高度上限），其他狀態碼代表載入失敗。
/// 圖片解碼是真的非同步工作，pump 之後要呼叫 [loadImages]。
Future<void> withImageResponse(
  WidgetTester tester,
  int status,
  Future<void> Function() body,
) async {
  _stubAudioEvents();
  final bytes = (await tester.runAsync(_tallPng))!;
  imageCache.clear();
  imageCache.clearLiveImages();
  debugNetworkImageHttpClientProvider = () => _FakeHttpClient(status, bytes);
  try {
    await body();
  } finally {
    // binding 在測試本體結束時檢查 debug 變數，放 addTearDown 會太晚。
    debugNetworkImageHttpClientProvider = null;
    imageCache.clear();
    imageCache.clearLiveImages();
  }
}

Future<void> loadImages(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// `runAsync` 期間 audioplayers 的事件串流會真的去 listen，沒 stub 會讓測試
/// 因 MissingPluginException 失敗。事件頻道名稱帶 playerId，要在 create 時補上。
void _stubAudioEvents() {
  stubChannel('xyz.luan/audioplayers.global/events');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (
        call,
      ) async {
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          stubChannel('xyz.luan/audioplayers/events/$id');
        }
        return null;
      });
}

Future<List<int>> _tallPng() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 200, 800),
    Paint()..color = const Color(0xFF336699),
  );
  final image = await recorder.endRecording().toImage(200, 800);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

class _FakeHttpClient implements HttpClient {
  final int status;
  final List<int> bytes;

  _FakeHttpClient(this.status, this.bytes);

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeRequest(status, bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  final int status;
  final List<int> bytes;

  _FakeRequest(this.status, this.bytes);

  @override
  Future<HttpClientResponse> close() async => _FakeResponse(status, bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> bytes;

  _FakeResponse(this.statusCode, this.bytes);

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ── 版面 ──────────────────────────────────────────────────────────────────────

/// [text] 完整顯示：沒有行數上限造成的截字、沒有省略號，左右都在 [width] 內。
void expectFullyShown(WidgetTester tester, String text, double width) {
  final finder = find.text(text);
  expect(finder, findsOneWidget, reason: '找不到「$text」');
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: finder, matching: find.byType(RichText)),
  );
  expect(paragraph.didExceedMaxLines, isFalse, reason: '「$text」被行數上限截斷');
  expect(paragraph.overflow, isNot(TextOverflow.ellipsis), reason: '「$text」');
  final rect = tester.getRect(finder);
  expect(rect.left, greaterThanOrEqualTo(0), reason: '「$text」超出左緣');
  expect(rect.right, lessThanOrEqualTo(width), reason: '「$text」超出右緣');
}
