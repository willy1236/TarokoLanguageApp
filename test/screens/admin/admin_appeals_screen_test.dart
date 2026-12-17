// 後台申訴：列表、接受／駁回、錯誤訊息。回應依 收件匣與申訴.md §4 手寫
// （錄製時沒有申訴；resolve 會真的撤銷處置，不錄）。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/admin/admin_appeals_screen.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/widget_test_helpers.dart';

Widget _app() => MaterialApp(
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: const AdminAppealsScreen(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> seen;
  late List<Map<String, dynamic>> all;

  setUp(() {
    stubCommonChannels();
    seen = [];
    all = (loadSpecFixtureMap('get_api_admin_appeals.json')['appeals'] as List)
        .cast<Map<String, dynamic>>();
  });
  tearDown(restoreHttp);

  void install({http.Response Function(http.Request)? resolve}) {
    ApiClient.httpClient = MockClient((r) async {
      seen.add(r);
      if (r.method == 'POST') {
        final response =
            resolve?.call(r) ??
            jsonResponse(
              loadSpecFixtureMap('post_api_admin_appeal_resolve.json'),
            );
        // 處理成功的那筆離開待處理列表。
        if (response.statusCode == 200) all[0]['status'] = 'accepted';
        return response;
      }
      final status = r.url.queryParameters['status'];
      return jsonResponse({
        'appeals': [
          for (final a in all)
            if (a['status'] == status) a,
        ],
      });
    });
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
  }

  Future<void> fillReply(
    WidgetTester tester,
    String button,
    String reply,
  ) async {
    await tester.tap(
      find
          .widgetWithText(
            button == '接受' ? FilledButton : OutlinedButton,
            button,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), reply);
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
  }

  testWidgets('接受：回覆必填、二次確認，成功後顯示是否退回違規次數與解除停權，列表移除', (tester) async {
    install();
    await open(tester);

    await tester.tap(find.widgetWithText(FilledButton, '接受'));
    await tester.pumpAndSettle();
    expect(find.text('給申訴人的回覆（必填）'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '下一步'))
          .onPressed,
      isNull,
      reason: '沒填回覆不能下一步',
    );
    await tester.enterText(find.byType(TextField), ' 經複查不是廣告 ');
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    expect(find.textContaining('確定接受「作者」的申訴並撤銷處置？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '接受').last);
    await tester.pumpAndSettle();

    final post = seen.singleWhere((r) => r.method == 'POST');
    expect(post.url.path, '/api/admin/appeals/7/resolve');
    expect(jsonDecode(post.body), {'decision': 'accept', 'reply': '經複查不是廣告'});
    expect(find.textContaining('違規次數已退回'), findsOneWidget);
    expect(find.textContaining('沒有解除停權'), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('這是部落活動的公告，不是廣告'), findsNothing);
  });

  testWidgets('駁回：送 reject 與回覆', (tester) async {
    install(
      resolve: (_) => jsonResponse({
        'ok': true,
        'status': 'rejected',
        'strike_reverted': false,
        'unlocked': false,
      }),
    );
    await open(tester);
    await fillReply(tester, '駁回', '內容確實是廣告');
    await tester.tap(find.widgetWithText(FilledButton, '駁回').last);
    await tester.pumpAndSettle();

    expect(jsonDecode(seen.singleWhere((r) => r.method == 'POST').body), {
      'decision': 'reject',
      'reply': '內容確實是廣告',
    });
    expect(find.text('已駁回申訴'), findsOneWidget);
  });
}
