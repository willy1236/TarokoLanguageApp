// 發送提醒表單的「發送時間不能晚於活動結束」。
// 選時間流程：點「指定時間」→ 日期選擇器（按確定）→ 時間選擇器（按確定）。
// 日期選擇器預設日與時間選擇器預設時間都由畫面決定，測試不需輸入。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/events/reminder_compose_screen.dart';

import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

Widget _app(DateTime? endsAt) => MaterialApp(
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: ReminderComposeScreen(
    eventId: 1,
    eventTitle: '豐年祭',
    eventEndsAt: endsAt,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(restoreHttp);

  group('選擇發送時間', () {
    Future<void> openPicker(WidgetTester tester) async {
      usePhoneSurface(tester);
      await tester.tap(find.text('指定時間'));
      await tester.pumpAndSettle();
    }

    Future<void> confirmDialog(WidgetTester tester) async {
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    testWidgets('選到活動結束之後的時間：提示並不採用', (tester) async {
      // 時間選擇器預設 1 小時後，活動 30 分鐘後結束 → 一定晚於結束。
      final now = DateTime.now();
      if (now.hour >= 23) {
        markTestSkipped('接近午夜時預設時間會跨日，結果不固定');
        return;
      }
      final endsAt = now.add(const Duration(minutes: 30));
      await tester.pumpWidget(_app(endsAt));
      await openPicker(tester);
      await confirmDialog(tester); // 日期
      await confirmDialog(tester); // 時間

      expect(find.textContaining('發送時間不能晚於活動結束'), findsOneWidget);
      // 沒被採用：沒有出現已選時間那一列
      expect(find.byIcon(Icons.event), findsNothing);
    });
  });
}
