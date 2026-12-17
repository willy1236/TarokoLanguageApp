// 測驗範圍改版（docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md）驗收測試的共用樣板。
import 'dart:convert';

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
