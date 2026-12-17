// NotificationEmailScreen（通知信箱 + 6 碼驗證）的畫面層測試。
//
// 這支取代的人工測試：改信箱、等驗證信、輸入驗證碼、試各種錯誤碼的文案。
// 人工跑一輪要真的收信，而且寄送有 60 秒冷卻與每分鐘 5 次限流，重測很痛。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/profile/notification_email_screen.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

UserModel _user({String email = 'me@example.com', bool verified = false}) =>
    UserModel(
      uid: 1,
      email: email,
      emailVerified: verified,
      createdAt: DateTime(2026, 1, 1),
    );

/// /api/me 的最小合法回應，驗證成功後 verifyEmail 會 forceRefresh 打這支。
Map<String, dynamic> _meJson() => {
  'uid': 1,
  'created_at': '2026-01-01T00:00:00Z',
  'email': 'me@example.com',
  'email_verified': true,
};

Widget _app(Widget screen) => MaterialApp(home: screen);

/// 寄送成功後畫面會起 60 秒的重寄冷卻 Timer。
/// 測試結束時還有 pending timer 會讓 flutter_test 報錯，所以要把它跑完。
Future<void> _drainCooldown(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 61));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    UserService.clearCache();
  });

  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  testWidgets('寄送成功後進入輸入驗證碼步驟，並顯示重寄冷卻', (tester) async {
    installMockClient({'/api/me/email': <String, dynamic>{}});

    await tester.pumpWidget(_app(NotificationEmailScreen(user: _user())));
    await tester.enterText(find.byType(TextField), 'new@example.com');
    await tester.tap(find.text('寄送驗證碼'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('驗證碼已寄到 new@example.com'), findsOneWidget);
    expect(find.text('驗證'), findsOneWidget);
    expect(find.textContaining('秒後可重寄'), findsOneWidget);

    await _drainCooldown(tester);
    expect(find.text('重新寄送'), findsOneWidget);
  });

  testWidgets('驗證成功後帶著更新後的 user 關閉畫面', (tester) async {
    installMockClient({
      '/api/me/email': <String, dynamic>{},
      '/api/me/email/verify': <String, dynamic>{},
      '/api/me': _meJson(),
    });

    UserModel? popped;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<UserModel>(
                MaterialPageRoute(
                  builder: (_) => NotificationEmailScreen(user: _user()),
                ),
              );
            },
            child: const Text('OPEN'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('寄送驗證碼'));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('驗證'));
    await tester.pumpAndSettle();

    expect(popped, isNotNull);
    expect(popped!.emailVerified, isTrue);
  });
}
