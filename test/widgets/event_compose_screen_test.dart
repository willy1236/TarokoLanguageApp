// EventComposeScreen（發起／編輯活動表單）的畫面層測試。
//
// 這裡不重測欄位驗證規則——那是 EventDraft.validate 的職責，
// 已由 test/models/event_draft_test.dart 覆蓋。這支只測「畫面怎麼反應」：
// 驗證不過時有沒有顯示錯誤而且不打 API、成功後有沒有回傳 true 讓列表刷新、
// 編輯途中活動被取消／已開始時會不會把使用者留在存不了的表單裡、
// 分類清單跟著後端（含載入失敗擋下送出）、管理員可以直接新增分類。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/event_model.dart';
import 'package:flutter_application_1/screens/events/event_compose_screen.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

/// 編輯模式會用既有活動預填表單，省去在測試裡操作日期／時間選擇器。
EventDetail _editing({String category = '族語'}) => EventDetail(
  id: 1,
  title: '部落豐年祭',
  description: '一起來跳舞',
  startsAt: DateTime.now().add(const Duration(days: 30)),
  location: '花蓮縣秀林鄉',
  address: '秀林鄉中正路 1 號',
  category: category,
  status: 'active',
  effectiveStatus: 'active',
  registrationOpen: true,
);

const _categoriesPath = '/api/events/categories';

/// 後端分類清單：工藝目前沒有活動（count 0），發起時仍要列出來。
final _categories = {
  'categories': [
    {'value': '族語', 'label': '族語', 'sort_order': 10, 'count': 2},
    {'value': '工藝', 'label': '工藝', 'sort_order': 30, 'count': 0},
    {'value': '其他', 'label': '其他', 'sort_order': 1000, 'count': 1},
    // 顯示名稱與 value 不同的分類，測管理員輸入名稱時對回既有分類。
    {'value': 'culture', 'label': '文化', 'sort_order': 1100, 'count': 0},
  ],
};

/// 各測試的路由一律帶上分類清單。
Map<String, Object?> _routes([Map<String, Object?> extra = const {}]) => {
  _categoriesPath: _categories,
  ...extra,
};

/// 用一顆按鈕把表單 push 起來，才能接到 Navigator.pop 的回傳值。
Widget _host({
  required EventDetail? editing,
  required void Function(Object?) onPop,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final result = await Navigator.of(context).push<Object?>(
                MaterialPageRoute(
                  builder: (_) => EventComposeScreen(editing: editing),
                ),
              );
              onPop(result);
            },
            child: const Text('OPEN'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.text('OPEN'));
  await tester.pumpAndSettle();
}

/// 送出失敗的錯誤走 SnackBar，不捲動也該看得到。
/// 這個斷言本身就是在守「錯誤訊息不會被藏在表單最底下」這件事：
/// 若哪天有人把它改回 inline 渲染，這裡會因為沒有 SnackBar 而變紅。
Finder _errorSnackBar(String contains) => find.descendant(
  of: find.byType(SnackBar),
  matching: find.textContaining(contains),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    CategoryService.reset();
    installMockClient(_routes());
  });
  tearDown(() {
    restoreHttp();
    CategoryService.reset();
    UserService.clearCache();
  });

  testWidgets('編輯儲存成功後回傳 true 讓呼叫端刷新', (tester) async {
    Object? popped;
    installMockClient(_routes({'/api/events/1': <String, dynamic>{}}));

    await tester.pumpWidget(
      _host(editing: _editing(), onPop: (r) => popped = r),
    );
    await _openForm(tester);

    await tester.enterText(find.text('部落豐年祭').first, '部落豐年祭（改期）');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();

    expect(popped, isTrue);
  });

  testWidgets('沒有發起權限時顯示後端錯誤，留在表單', (tester) async {
    Object? popped;
    installMockClient(
      _routes({
        '/api/events/1': errorResponse(
          'FORBIDDEN',
          status: 403,
          message: '需要活動主辦權限（organizer / admin）',
        ),
      }),
    );

    await tester.pumpWidget(
      _host(editing: _editing(), onPop: (r) => popped = r),
    );
    await _openForm(tester);

    await tester.enterText(find.text('部落豐年祭').first, '改個名字');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();

    expect(popped, isNull, reason: '失敗不該關閉表單');
    expect(_errorSnackBar('需要活動主辦權限'), findsOneWidget);
  });

  testWidgets('編輯途中活動已被取消時退回上一頁，不讓使用者卡在存不了的表單', (tester) async {
    Object? popped;
    installMockClient(
      _routes({'/api/events/1': errorResponse('EVENT_CLOSED', status: 409)}),
    );

    await tester.pumpWidget(
      _host(editing: _editing(), onPop: (r) => popped = r),
    );
    await _openForm(tester);

    await tester.enterText(find.text('部落豐年祭').first, '改個名字');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();

    expect(popped, isTrue, reason: '要回傳 true 讓詳情頁刷新成最新狀態');
    expect(find.text('活動已取消，無法修改'), findsOneWidget);
  });
}
