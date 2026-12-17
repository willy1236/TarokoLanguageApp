// 收件匣相關推播：payload 依 收件匣與申訴.md §0、§4.2、§5.1 與
// 內部管理.md §8.7.1 手寫。
// 審核推播帶 case_id 開處置詳情、帶 inbox_id 標已讀；公告推播開收件匣公告分頁；
// 申訴成立解除停權時解除唯讀；收件匣類推播一到就重抓未讀數。

import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:flutter_application_1/main.dart'
    show navigatorKey, scaffoldMessengerKey;
import 'package:flutter_application_1/services/account_lock_controller.dart';
import 'package:flutter_application_1/services/fcm_service.dart';
import 'package:flutter_application_1/services/notification_summary_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

RemoteMessage _moderation(Map<String, dynamic> extra) => RemoteMessage(
  data: {'type': 'moderation', ...extra},
  notification: const RemoteNotification(title: '違規已確認', body: '第 1 次違規'),
);

Widget _app() => MaterialApp(
  navigatorKey: navigatorKey,
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: const Scaffold(body: SizedBox()),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> seen;
  late List<int> openedCases;
  late List<int> openedPosts;
  late List<int?> openedComments;
  late List<String> openedInbox;

  setUp(() {
    stubCommonChannels();
    seen = [];
    openedCases = [];
    openedPosts = [];
    openedComments = [];
    openedInbox = [];
    FcmService.onModerationCaseTapped = openedCases.add;
    FcmService.onForumReplyTapped = (postId, commentId) {
      openedPosts.add(postId);
      openedComments.add(commentId);
    };
    FcmService.onInboxTapped = openedInbox.add;
    installMockClient({
      '/api/inbox/read': {'ok': true, 'marked': 1},
      '/api/notifications/summary': {
        'inbox': {'moderation': 1, 'total': 1},
        'total': 1,
      },
      '/api/me': {'uid': 1, 'created_at': '2026-01-01T00:00:00Z'},
    }, onRequest: seen.add);
  });

  tearDown(() {
    restoreHttp();
    FcmService.onModerationCaseTapped = null;
    FcmService.onForumReplyTapped = null;
    FcmService.onInboxTapped = null;
    accountLockController.setLocked(false);
    NotificationSummaryService.clear();
    UserService.clearCache();
  });

  List<Object?> readBodies() => [
    for (final r in seen.where((r) => r.url.path == '/api/inbox/read'))
      jsonDecode(r.body),
  ];

  int summaryRequests() =>
      seen.where((r) => r.url.path == '/api/notifications/summary').length;

  testWidgets('背景點審核推播：有 case_id 開處置詳情並標已讀，不彈對話框', (tester) async {
    await tester.pumpWidget(_app());

    FcmService.handleOpenedMessage(
      _moderation({
        'action': 'case_confirmed',
        'case_id': '31',
        'inbox_id': '901',
      }),
    );
    await tester.pumpAndSettle();

    expect(openedCases, [31]);
    expect(readBodies(), [
      {
        'ids': [901],
      },
    ]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('背景點論壇回覆推播：照舊開貼文，帶 inbox_id 時一併標已讀', (tester) async {
    await tester.pumpWidget(_app());

    FcmService.handleOpenedMessage(
      const RemoteMessage(
        data: {
          'type': 'reply_post',
          'post_id': '13',
          'comment_id': '8',
          'inbox_id': '6',
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(openedPosts, [13]);
    expect(readBodies(), [
      {
        'ids': [6],
      },
    ]);

    seen.clear();
    FcmService.handleOpenedMessage(
      const RemoteMessage(data: {'type': 'reply_post', 'post_id': '14'}),
    );
    await tester.pumpAndSettle();

    expect(openedPosts, [13, 14]);
    // 帶 comment_id 的捲到那則；舊推播沒帶就停在頂端。
    expect(openedComments, [8, null]);
    expect(readBodies(), isEmpty);
  });

  testWidgets('申訴成立且解除停權：解除唯讀並重抓 /api/me', (tester) async {
    accountLockController.setLocked(true);
    await tester.pumpWidget(_app());

    FcmService.handleForegroundMessage(
      _moderation({
        'action': 'appeal_accepted',
        'case_id': '31',
        'account_unlocked': 'true',
      }),
    );
    await tester.pumpAndSettle();

    expect(accountLockController.locked, isFalse);
    expect(seen.where((r) => r.url.path == '/api/me'), hasLength(1));
  });

  testWidgets('收件匣類推播一到就重抓未讀數；配對通話結束這類不屬於收件匣的不重抓', (tester) async {
    await tester.pumpWidget(_app());

    FcmService.handleForegroundMessage(
      _moderation({'action': 'case_opened', 'case_id': '31'}),
    );
    await tester.pumpAndSettle();
    expect(summaryRequests(), 1);
    expect(NotificationSummaryService.notifier.value.inbox.moderation, 1);

    // 通話畫面開著，交給它處理，不彈本地通知。
    FcmService.onVideoSessionEnded = (_) {};
    addTearDown(() => FcmService.onVideoSessionEnded = null);
    FcmService.handleForegroundMessage(
      const RemoteMessage(
        data: {'type': 'video_session_ended', 'session_id': '1'},
      ),
    );
    await tester.pumpAndSettle();
    expect(summaryRequests(), 1);

    // 活動有更新也進收件匣（背景點擊路徑，不必準備本機通知外掛）。
    FcmService.handleOpenedMessage(
      const RemoteMessage(data: {'type': 'event_updated', 'event_id': '7'}),
    );
    await tester.pumpAndSettle();
    expect(summaryRequests(), 2);
  });
}
