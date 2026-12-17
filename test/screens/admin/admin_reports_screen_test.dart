// 檢舉佇列畫面：預覽呈現、下一頁、狀態切換、ADMIN_ONLY 退出後台。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/admin/admin_error.dart';
import 'package:flutter_application_1/screens/admin/admin_reports_screen.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../../helpers/widget_test_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(scaffoldMessengerKey: scaffoldMessengerKey, home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  testWidgets('403 ADMIN_ONLY：顯示訊息、重抓 /api/me、退出後台', (tester) async {
    var meFetched = 0;
    installMockClient(
      {
        '/api/admin/forum/reports': errorResponse(
          'ADMIN_ONLY',
          status: 403,
          message: '只有管理員可以使用',
        ),
        '/api/me': {
          'uid': 1,
          'created_at': '2026-01-01T00:00:00Z',
          'role': 'user',
        },
      },
      onRequest: (r) {
        if (r.url.path == '/api/me') meFetched++;
      },
    );
    UserService.currentUid = 1;

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => pushAdmin(context, const AdminReportsScreen()),
              child: const Text('進後台'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('進後台'));
    await tester.pumpAndSettle();

    expect(find.text('進後台'), findsOneWidget, reason: '已退回進入後台前的畫面');
    expect(find.text('檢舉佇列'), findsNothing);
    expect(find.text('只有管理員可以使用'), findsOneWidget);
    expect(meFetched, 1);
    expect(UserService.cachedUser?.role, 'user');
  });
}
