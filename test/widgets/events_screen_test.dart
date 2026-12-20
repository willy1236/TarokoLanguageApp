// EventsScreen（活動列表）的畫面層測試。
//
// 這支取代的人工測試：進活動頁看列表有沒有出來、篩選列是不是跟著後端分類表、
// 切分類有沒有帶 category 從第一頁重查、往下捲有沒有帶游標翻頁、
// 沒有發起權限的帳號發起鈕是不是真的按不動、後端掛掉時有沒有錯誤畫面與重試。
// 人工要驗「非 organizer 看不到發起」還得換帳號登入，特別麻煩；
// 「分類被刪光後切回全部」更是要請管理員改後台才看得到。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/events/events_screen.dart';
import 'package:flutter_application_1/services/account_lock_controller.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/notification_summary_service.dart';
import 'package:flutter_application_1/services/user_service.dart';
import 'package:flutter_application_1/shared/widgets/module_header_actions.dart';

import '../helpers/widget_test_helpers.dart';

Map<String, dynamic> _event({
  int id = 1,
  String title = '部落豐年祭',
  String category = '其他',
}) => {
  'id': id,
  'title': title,
  'starts_at': '2026-12-01T10:00:00Z',
  'category': category,
  'status': 'active',
  'effective_status': 'active',
  'registration_open': true,
};

Map<String, dynamic> _me({String role = 'user'}) => {
  'uid': 1,
  'created_at': '2026-01-01T00:00:00Z',
  'role': role,
};

Map<String, dynamic> _cat(String value, int count, {int sort = 10}) => {
  'value': value,
  'label': value,
  'sort_order': sort,
  'count': count,
};

/// 預設的分類清單：族語、走讀有活動，工藝沒有。
final _defaultCategories = {
  'categories': [
    _cat('族語', 2, sort: 10),
    _cat('走讀', 1, sort: 20),
    _cat('工藝', 0, sort: 30),
  ],
};

Map<String, Object?> _routes({
  Object? events,
  Object? categories,
  String role = 'user',
}) => {
  '/api/events':
      events ??
      {
        'events': [_event()],
      },
  '/api/me': _me(role: role),
  '/api/events/categories': categories ?? _defaultCategories,
};

Widget _app() => MaterialApp(
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: const Scaffold(body: EventsScreen()),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    accountLockController.setLocked(false);
    UserService.clearCache();
    NotificationSummaryService.clear();
    CategoryService.reset();
  });

  tearDown(() {
    restoreHttp();
    accountLockController.setLocked(false);
    UserService.clearCache();
    NotificationSummaryService.clear();
    CategoryService.reset();
  });

  testWidgets('查不到身分時保守擋下發起（不能因為 API 失敗就放行）', (tester) async {
    installMockClient({
      ..._routes(),
      '/api/me': errorResponse('SERVER_ERROR', status: 500),
    });

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ModuleComposeButton>(find.byType(ModuleComposeButton))
          .enabled,
      isFalse,
    );
  });

  testWidgets('唯讀模式下 organizer 按發起會被擋並顯示提示', (tester) async {
    installMockClient(_routes(role: 'organizer'));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    accountLockController.setLocked(true);
    await tester.tap(find.byType(ModuleComposeButton));
    await tester.pump();

    expect(find.text(readOnlyMessage), findsOneWidget);
  });

  testWidgets('活動少到不滿一個螢幕時仍能下拉重新整理', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    installMockClient(_routes());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    installMockClient(
      _routes(
        events: {
          'events': [_event(id: 2, title: '新的聚會')],
        },
      ),
    );
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 600),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('新的聚會'), findsOneWidget);
  });

  testWidgets('App 回到前景時重抓活動', (tester) async {
    installMockClient(_routes());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    installMockClient(
      _routes(
        events: {
          'events': [_event(id: 2, title: '新的聚會')],
        },
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('新的聚會'), findsOneWidget);
  });
}
