// 帳號的一生：第一次登入要走完哪些關卡才進得了首頁，刪除後能不能反悔。
// 取代的人工重測：要有全新的 Google 帳號，或真的刪掉一個帳號。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/auth/complete_profile_screen.dart';
import 'package:flutter_application_1/screens/auth/login_screen.dart';
import 'package:flutter_application_1/screens/profile/profile_screen.dart';
import 'package:flutter_application_1/services/category_service.dart';

import '../helpers/birth_date_test_helpers.dart';
import '../helpers/fake_backend.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetGlobals();
    CategoryService.reset();
  });
  tearDown(() {
    restoreHttp();
    resetGlobals();
  });

  /// 從啟動畫面開 App；登入與 Google 名稱換成假的，其餘都是真的畫面。
  Future<void> launch(WidgetTester tester, FakeBackend backend) async {
    backend.install();
    usePhoneSurface(tester);
    await tester.pumpWidget(
      buildTestApp(
        overrides: {
          '/login': (_) => LoginScreen(signInWithGoogle: backend.signIn),
          '/complete-profile': (_) =>
              CompleteProfileScreen(readGoogleName: () => '王小華'),
        },
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    await pumpFrames(tester, times: 10);
  }

  Future<void> tapText(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await pumpFrames(tester, times: 10);
  }

  testWidgets('新使用者：登入 → 同意兩份條款 → 完善資料 → 首頁', (tester) async {
    final backend = FakeBackend(profileCompleted: false, consented: {});
    await launch(tester, backend);

    await tapText(tester, find.text('Google'));
    await tapText(tester, find.text('同意《服務條款》'));
    await tapText(tester, find.text('同意《隱私權政策》'));
    expect(backend.consented, {'tos', 'privacy'});

    expect(find.text('完善你的個人資料'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, '論壇、視訊、好友都會顯示這個名字'),
      '小華',
    );
    await pickBirthDate(tester, year: 2000, day: 5);
    await tapText(tester, find.text('完　成'));
    await tapText(tester, find.text('確認'));

    expect(backend.profileCompleted, isTrue);
    expect(backend.birthDate, matches(RegExp(r'^2000-\d{2}-05$')));
    expect(find.text('立即簽到'), findsOneWidget);
  });

  testWidgets('刪除帳號 → 回登入頁 → 重新登入 → 重新啟用 → 首頁，資料還在', (tester) async {
    final backend = FakeBackend(millet: 321);
    await launch(tester, backend);
    await tapText(tester, find.text('Google'));
    expect(find.text('321'), findsOneWidget);

    await tapText(tester, find.text('我的'));
    // 刪除帳號在個人頁最底下，捲到了才會建出來。
    await tester.drag(
      find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -5000),
    );
    await pumpFrames(tester);
    await tapText(tester, find.text('刪除帳號'));
    final submit = find.widgetWithText(ElevatedButton, '刪除帳號');
    expect(
      tester.widget<ElevatedButton>(submit).onPressed,
      isNull,
      reason: '勾選已了解之前不能送出',
    );
    await tapText(tester, find.byType(CheckboxListTile));
    await tapText(tester, submit);

    expect(find.text('已申請刪除帳號'), findsOneWidget);
    expect(find.text('2027/01/31'), findsOneWidget);
    expect(backend.accountState, 'pending_deletion');
    expect(backend.storage, isEmpty, reason: '手機上不能留著登入狀態');

    await tapText(tester, find.text('我知道了'));
    await tapText(tester, find.text('Google'));
    expect(find.text('帳號刪除中'), findsOneWidget);

    await tapText(tester, find.text('重新啟用帳號'));
    expect(backend.accountState, 'active');
    expect(find.text('321'), findsOneWidget);
  });
}
