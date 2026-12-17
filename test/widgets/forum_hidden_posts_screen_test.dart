// 「已隱藏的貼文」頁（決策紀錄 A47）：列出、分頁、空狀態、錯誤重試、取消隱藏，
// 以及從詳情返回時依最後狀態決定去留（取消後又重新隱藏的要保留）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/screens/forum/forum_hidden_posts_screen.dart';

import '../helpers/widget_test_helpers.dart';

Map<String, dynamic> _postJson(int id, {bool isHidden = true}) => {
  'id': id,
  'board': {'id': 1, 'slug': 'life', 'name': '生活'},
  'title': '隱藏的貼文 $id',
  'body': '內文',
  'like_count': 0,
  'comment_count': 0,
  'is_pinned': false,
  'is_liked': false,
  'is_bookmarked': false,
  'is_hidden': isHidden,
  'reported_by_me': false,
  'images': <String>[],
  'tags': <Map<String, dynamic>>[],
  'created_at': '2026-08-01T11:00:00.000Z',
  'updated_at': '2026-08-01T11:00:00.000Z',
  'author': {
    'uid': 8,
    'display_name': 'Pisaw',
    'avatar_url': null,
    'friend_code': 'AUTH2345',
  },
};

/// 假後端：隱藏清單、貼文詳情、留言、隱藏／取消隱藏。
class _FakeApi {
  _FakeApi({List<int>? ids}) : ids = ids ?? [1];

  final List<int> ids;
  final Set<int> hidden = {};
  int listStatus = 200;
  int unhideStatus = 200;
  final List<String?> listCursors = [];
  final List<String> hideCalls = [];

  MockClient client() {
    hidden.addAll(ids);
    return MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/forum/hidden-posts') {
        final cursor = request.url.queryParameters['cursor'];
        listCursors.add(cursor);
        if (listStatus != 200) {
          return errorResponse('INTERNAL', status: listStatus, message: '壞了');
        }
        if (cursor != null) {
          return jsonResponse({
            'posts': [_postJson(100)],
            'next_cursor': null,
            'page_info': {'next_cursor': null, 'has_more': false},
          });
        }
        return jsonResponse({
          'posts': [for (final id in ids) _postJson(id)],
          'next_cursor': null,
          'page_info': {'next_cursor': null, 'has_more': false},
        });
      }
      final hide = RegExp(r'^/api/forum/posts/(\d+)/hide$').firstMatch(path);
      if (hide != null) {
        final id = int.parse(hide.group(1)!);
        hideCalls.add('${request.method} $id');
        if (request.method == 'DELETE') {
          if (unhideStatus != 200) {
            return errorResponse(
              'INTERNAL',
              status: unhideStatus,
              message: '取消失敗',
            );
          }
          hidden.remove(id);
          return jsonResponse({'is_hidden': false});
        }
        hidden.add(id);
        return jsonResponse({'is_hidden': true});
      }
      if (path.endsWith('/comments')) {
        return jsonResponse({
          'comments': <Object>[],
          'replies': <Object>[],
          'page_info': {'next_cursor': null, 'has_more': false},
        });
      }
      final detail = RegExp(r'^/api/forum/posts/(\d+)$').firstMatch(path);
      if (detail != null) {
        final id = int.parse(detail.group(1)!);
        return jsonResponse({
          'post': _postJson(id, isHidden: hidden.contains(id)),
        });
      }
      return http.Response('not found', 404);
    });
  }
}

Future<void> _pumpScreen(WidgetTester tester, _FakeApi api) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  ApiClient.httpClient = api.client();
  await tester.pumpWidget(const MaterialApp(home: ForumHiddenPostsScreen()));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubSecureStorage);
  tearDown(restoreHttp);

  testWidgets('按「取消隱藏」送出 DELETE，成功後立刻移除並提示', (tester) async {
    final api = _FakeApi(ids: [1, 2]);
    await _pumpScreen(tester, api);

    await tester.tap(find.text('取消隱藏').first);
    await tester.pumpAndSettle();

    expect(api.hideCalls, ['DELETE 1']);
    expect(find.text('隱藏的貼文 1'), findsNothing);
    expect(find.text('隱藏的貼文 2'), findsOneWidget);
    expect(find.text('已取消隱藏'), findsOneWidget);
  });
}
