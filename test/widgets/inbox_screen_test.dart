// 收件匣畫面：預選分類、點一則的去向、標已讀、全部已讀只清當前分類。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/screens/forum/forum_detail_screen.dart';
import 'package:flutter_application_1/screens/inbox/inbox_screen.dart';
import 'package:flutter_application_1/services/notification_summary_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

Map<String, dynamic> _item(
  int id, {
  required String category,
  required String kind,
  String title = '標題',
  String? body = '內文',
  bool isRead = false,
  int? postId,
  int? commentId,
  int? eventId,
  int? caseId,
  String? imageUrl,
  Map<String, dynamic>? actor,
  String targetState = 'ok',
}) => {
  'id': id,
  'category': category,
  'kind': kind,
  'title': title,
  'body': body,
  'is_read': isRead,
  'created_at': '2026-09-30T08:00:00Z',
  'post_id': postId,
  'comment_id': commentId,
  'event_id': eventId,
  'case_id': caseId,
  'image_url': imageUrl,
  'actor': actor,
  'target_state': targetState,
};

final _reply = _item(
  1,
  category: 'forum',
  kind: 'reply_comment',
  title: '有人回覆你的留言',
  body: '求救！！',
  postId: 13,
  commentId: 8,
  actor: {'display_name': 'Kenny', 'friend_code': 'TRZUZZM9'},
);
final _removedEvent = _item(
  2,
  category: 'event',
  kind: 'event_removed',
  title: '您參加的部落走讀已下架',
  eventId: 55,
  targetState: 'removed',
);
final _reminder = _item(
  3,
  category: 'event',
  kind: 'event_reminder',
  title: '活動提醒',
  eventId: 43,
);
final _announcement = _item(
  4,
  category: 'announcement',
  kind: 'announcement',
  title: '系統維護公告',
  body: '週六凌晨維護',
);
final _role = _item(
  5,
  category: 'moderation',
  kind: 'account_role',
  title: '帳號權限已變更',
  body: '你現在是活動發起人',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> seen;
  late List<Map<String, dynamic>> items;
  late Map<String, dynamic> unread;

  setUp(() {
    stubCommonChannels();
    seen = [];
    items = [_reply, _removedEvent, _reminder, _announcement, _role];
    unread = {
      'forum': 1,
      'event': 2,
      'moderation': 1,
      'announcement': 1,
      'total': 5,
    };
    ApiClient.httpClient = MockClient((request) async {
      seen.add(request);
      switch (request.url.path) {
        case '/api/inbox':
          final category = request.url.queryParameters['category'];
          return jsonResponse({
            'items': [
              for (final i in items)
                if (category == null || i['category'] == category) i,
            ],
            'unread': unread,
            'page_info': {'next_cursor': null, 'has_more': false},
          });
        case '/api/inbox/read':
          return jsonResponse({'ok': true, 'marked': 1});
        case '/api/notifications/summary':
          return jsonResponse({'inbox': unread, 'total': unread['total']});
        case '/api/shop/items':
          return jsonResponse({'items': []});
        case '/api/me':
          return jsonResponse({'uid': 1, 'created_at': '2026-01-01T00:00:00Z'});
      }
      return errorResponse('NOT_FOUND', status: 404);
    });
  });
  tearDown(() {
    restoreHttp();
    NotificationSummaryService.clear();
    UserService.clearCache();
  });

  Future<void> open(WidgetTester tester, {String? category}) async {
    await tester.pumpWidget(wrapScreen(InboxScreen(initialCategory: category)));
    await tester.pumpAndSettle();
  }

  List<http.Request> requests(String path) =>
      seen.where((r) => r.url.path == path).toList();

  List<Object?> readBodies() => [
    for (final r in requests('/api/inbox/read')) jsonDecode(r.body),
  ];

  testWidgets('論壇回覆顯示回覆者暱稱；點了標已讀並開貼文、帶留言 id', (tester) async {
    await open(tester, category: 'forum');

    expect(find.textContaining('Kenny', findRichText: true), findsOneWidget);
    expect(find.text('求救！！'), findsOneWidget);
    expect(find.byKey(const ValueKey('inbox-unread')), findsOneWidget);

    await tester.tap(find.text('求救！！'));
    await tester.pumpAndSettle();

    expect(readBodies(), [
      {
        'ids': [1],
      },
    ]);
    final detail = tester.widget<ForumDetailScreen>(
      find.byType(ForumDetailScreen),
    );
    expect(detail.postId, 13);
    expect(detail.focusCommentId, 8);
  });

  testWidgets('全部已讀只清當前分類；「全部」分頁清全部', (tester) async {
    await open(tester, category: 'event');

    await tester.tap(find.text('全部已讀'));
    await tester.pumpAndSettle();
    expect(readBodies().last, {'all': true, 'category': 'event'});
    expect(find.byKey(const ValueKey('inbox-unread')), findsNothing);

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部已讀'));
    await tester.pumpAndSettle();
    expect(readBodies().last, {'all': true});
  });
}
