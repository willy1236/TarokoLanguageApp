// 管理員在既有畫面（貼文詳情、留言）上的入口：只有管理員看得到，流程含理由與二次確認。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/forum/forum_detail_screen.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../../helpers/widget_test_helpers.dart';

Map<String, dynamic> _author(String friendCode) => {
  'uid': 2,
  'display_name': '作者',
  'friend_code': friendCode,
};

Map<String, dynamic> _post({bool pinned = false, String author = 'OTHER123'}) =>
    {
      'post': {
        'id': 7,
        'board': {'id': 1, 'slug': 'general', 'name': '綜合'},
        'title': '貼文標題',
        'body': '貼文內文',
        'like_count': 0,
        'comment_count': 1,
        'is_pinned': pinned,
        'is_liked': false,
        'is_bookmarked': false,
        'images': <String>[],
        'tags': <Object>[],
        'created_at': '2026-09-25T15:01:15.985Z',
        'updated_at': '2026-09-25T15:01:15.985Z',
        'author': _author(author),
      },
    };

final _comments = {
  'comments': [
    {
      'id': 70,
      'post_id': 7,
      'parent_comment_id': null,
      'body': '一則留言',
      'is_deleted': false,
      'like_count': 0,
      'is_liked': false,
      'created_at': '2026-09-25T16:00:00.000Z',
      'author': _author('OTHER123'),
    },
  ],
  'replies': <Object>[],
  'page_info': {'next_cursor': null, 'has_more': false},
};

void _login(String role) {
  UserService.currentUid = 1;
  UserService.cacheUser(
    UserModel(
      uid: 1,
      email: '',
      createdAt: DateTime(2026),
      friendCode: 'ADMIN001',
      role: role,
    ),
  );
}

Widget _app({List<Object?>? popped}) => MaterialApp(
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () async {
          final result = await Navigator.of(context)
              .push(ForumDetailScreen.route(postId: 7));
          popped?.add(result);
        },
        child: const Text('開貼文'),
      ),
    ),
  ),
);

Future<void> _openPost(WidgetTester tester) async {
  await tester.tap(find.text('開貼文'));
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byType(PopupMenuButton<String>));
  await tester.pumpAndSettle();
}

/// 填理由 → 下一步 → 確認框按主按鈕。
Future<void> _fillReasonAndConfirm(
  WidgetTester tester,
  String confirmText,
) async {
  await tester.enterText(find.byType(TextField).last, '廣告洗版');
  await tester.pump();
  await tester.tap(find.text('下一步'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(confirmText).last);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  void mockForum({
    bool pinned = false,
    Map<String, Object?> extra = const {},
    void Function(String path, Map<String, dynamic> body)? onWrite,
    Duration writeDelay = Duration.zero,
  }) {
    installMockClient(
      {
        '/api/forum/posts/7': _post(pinned: pinned),
        '/api/forum/posts/7/comments': _comments,
        '/api/shop/items': {'items': <Object>[]},
        ...extra,
      },
      onRequest: (r) {
        if (r.method == 'POST') {
          onWrite?.call(r.url.path, jsonDecode(r.body) as Map<String, dynamic>);
        }
      },
      delayFor: (r) => r.method == 'POST' ? writeDelay : Duration.zero,
    );
  }

  testWidgets('一般使用者：選單只有隱藏與檢舉，沒有置頂與管理員下架', (tester) async {
    _login('user');
    mockForum();
    await tester.pumpWidget(_app());
    await _openPost(tester);
    await _openMenu(tester);

    final items = tester
        .widgetList<PopupMenuItem<String>>(find.byType(PopupMenuItem<String>))
        .map((item) => item.value);
    expect(items, ['hide', 'report']);
    expect(find.text('置頂'), findsNothing);
    expect(find.text('管理員下架'), findsNothing);
  });

  testWidgets('下架貼文：理由必填、二次確認、成功後關閉詳情並回報已刪除', (tester) async {
    _login('admin');
    final popped = <Object?>[];
    Map<String, dynamic>? sent;
    mockForum(
      extra: {
        '/api/admin/forum/posts/7/remove': {
          'case': {'id': 1},
          'auto_closed_report_ids': <int>[],
        },
      },
      onWrite: (_, body) => sent = body,
    );
    await tester.pumpWidget(_app(popped: popped));
    await _openPost(tester);

    await _openMenu(tester);
    await tester.tap(find.text('管理員下架').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '下一步'))
          .onPressed,
      isNull,
      reason: '沒填理由不能送出',
    );
    await _fillReasonAndConfirm(tester, '下架');

    expect(sent, {'reason': '廣告洗版'});
    expect(find.text('已下架，等待其他管理員二審'), findsOneWidget);
    expect(popped.single, isA<ForumDetailResult>());
    expect((popped.single as ForumDetailResult).deleted, isTrue);
  });
}
