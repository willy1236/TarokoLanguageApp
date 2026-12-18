// 訪客模式驗收測試（四）：訪客從 App 內登入成正式帳號。
// 依 docs/tickets/2026-12-17_訪客模式_任務拆解.md T-04 的驗收條件。
//
// 取代的人工重測：用訪客身分按各處登入入口，取消、失敗、成功，登入到一般／鎖定／
// 刪除中三種帳號，看畫面與資料有沒有殘留訪客的東西。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';
import 'package:flutter_application_1/services/session_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/flow_test_helpers.dart';
import '../helpers/guest_mode_app.dart';
import '../helpers/guest_mode_backend.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final realSignInAsGuest = SessionService.signInAsGuest;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetGuestGlobals();
    CategoryService.reset();
  });
  tearDown(() {
    restoreHttp();
    resetGuestGlobals();
    SessionService.signInAsGuest = realSignInAsGuest;
  });

  /// 訪客在「我的」按「登入／註冊」，停在登入頁。
  Future<GuestModeBackend> openLoginFromProfile(
    WidgetTester tester, {
    GuestModeBackend? backend,
  }) async {
    final b = backend ?? newBackend();
    await startAsGuest(tester, b);
    await tapTab(tester, '我的');
    await tapText(tester, '登入／註冊');
    expect(find.text('Google'), findsOneWidget);
    return b;
  }

  testWidgets('given 訪客 then 「我的」與各個登入後可使用畫面都有登入／註冊入口', (tester) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);

    await tapTab(tester, '廣場活動');
    expect(find.text('登入／註冊'), findsOneWidget);
    await tapTab(tester, '好友');
    expect(find.text('登入／註冊'), findsOneWidget);
    await tapTab(tester, '我的');
    expect(find.text('登入／註冊'), findsOneWidget);
    await tapText(tester, '視訊配對');
    expect(find.text('登入／註冊'), findsOneWidget);
  });

  testWidgets('given 訪客按讚被擋 when 在對話框選登入 then 開啟登入頁', (tester) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    await tapTab(tester, '學習影音');
    await tapText(tester, '文章');
    await tapFinder(tester, find.text('太魯閣族的織布').first, '文章標題');
    await tapFinder(tester, find.byIcon(Icons.favorite_border).first, '按讚');

    await tapText(tester, '登入');

    expect(find.text('Google'), findsOneWidget);
    expect(find.text('繼續逛逛'), findsOneWidget);
  });

  testWidgets('given 從訪客模式開啟登入頁 when 按繼續逛逛 then 回原畫面，仍是同一個訪客', (tester) async {
    final backend = await openLoginFromProfile(tester);
    final tokenBefore = backend.token;
    expect(find.text('先逛逛'), findsNothing);

    await tapText(tester, '繼續逛逛');

    expect(find.text('Google'), findsNothing);
    expect(find.text('顯示模式'), findsWidgets);
    expect(backend.token, tokenBefore);
    expect(guestModeController.isGuest, isTrue);
    expect(backend.guestSignIns, 1, reason: '沒有再建一個新訪客');
  });

  testWidgets('given 登入途中取消或後端失敗 then 登入頁仍可按繼續逛逛，訪客身分不動', (tester) async {
    final backend = await openLoginFromProfile(tester);
    final tokenBefore = backend.token;

    backend.memberSignInError = AuthException('使用者取消登入');
    await tapText(tester, 'Google');
    expect(find.text('使用者取消登入'), findsOneWidget);
    expect(find.text('繼續逛逛'), findsOneWidget);

    backend.memberSignInError = AuthException('登入失敗');
    await tapText(tester, 'Google');
    expect(find.text('繼續逛逛'), findsOneWidget);

    expect(backend.token, tokenBefore);
    expect(guestModeController.isGuest, isTrue);
    await tapText(tester, '繼續逛逛');
    expect(find.text('Google'), findsNothing);
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客 when Google 登入成既有會員 then 首頁是會員資料，返回不會回到訪客畫面', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    await tapTab(tester, '我的');
    await tapText(tester, '登入／註冊');
    // 訪客先把身分資料放進快取，登入後不該殘留。
    await UserService.fetchMe();
    expect(UserService.cachedUser?.provider, 'anonymous');

    await tapText(tester, 'Google');

    expect(guestModeController.isGuest, isFalse);
    expect(backend.tokenIsGuest, isFalse);
    expect(UserService.cachedUser?.provider, isNot('anonymous'));
    expect(find.text('立即簽到'), findsOneWidget);
    expect(find.textContaining(GuestModeBackend.memberName), findsWidgets);
    expect(find.textContaining('訪客'), findsNothing);
    expect(navigatorKey.currentState!.canPop(), isFalse, reason: '返回不能回到訪客畫面');
    expect(
      backend.callsTo('GET', '/api/checkin/status').single.asGuest,
      isFalse,
    );
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客 when 登入到新會員 then 進填基本資料流程', (tester) async {
    final backend = newBackend(
      memberConsented: {},
      memberProfileCompleted: false,
    );
    await openLoginFromProfile(tester, backend: backend);

    await tapText(tester, 'Google');

    // 新會員還沒同意條款：先到條款頁，同意後才進填基本資料。
    expect(find.text('同意《服務條款》'), findsOneWidget);
    await tapText(tester, '同意《服務條款》');
    await tapText(tester, '同意《隱私權政策》');

    expect(find.text('COMPLETE_PROFILE'), findsOneWidget);
    expect(guestModeController.isGuest, isFalse);
  });

  testWidgets('given 訪客 when 登入到鎖定帳號 then 進首頁且唯讀橫幅仍在', (tester) async {
    final backend = newBackend()..memberAccountState = 'locked';
    await openLoginFromProfile(tester, backend: backend);

    await tapText(tester, 'Google');

    expect(find.text(readOnlyBannerText), findsOneWidget);
    expect(find.text('立即簽到'), findsOneWidget);
    expect(guestModeController.isGuest, isFalse);
  });

  testWidgets('given 訪客 when 登入到刪除中帳號 then 進重新啟用畫面，沒有訪客的快取', (tester) async {
    final backend = newBackend()..memberAccountState = 'pending_deletion';
    await startAsGuest(tester, backend);
    await tapTab(tester, '我的');
    await UserService.fetchMe();
    await tapText(tester, '登入／註冊');

    await tapText(tester, 'Google');

    expect(find.text('帳號刪除中'), findsOneWidget);
    expect(UserService.cachedUser, isNull);
    expect(guestModeController.isGuest, isFalse);

    await tapText(tester, '重新啟用帳號');
    expect(backend.memberAccountState, 'active');
    expect(find.text('立即簽到'), findsOneWidget);
    expect(find.textContaining(GuestModeBackend.memberName), findsWidgets);
  });
}
