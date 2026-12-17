// 訪客模式驗收測試（一）：進得來——登入頁「先逛逛」、條款、重開、略過基本資料。
// 依 docs/tickets/2026-12-17_訪客模式_任務拆解.md T-02 的驗收條件與介面，
// 不依實作推期望值；前端先用假後端（test/helpers/guest_mode_backend.dart）。
//
// 取代的人工重測：全新安裝按「先逛逛」走完條款；殺掉 App 再開、開飛航模式再開，
// 看是不是還是訪客；條款更新後再開。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/auth/entry_route.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';
import 'package:flutter_application_1/services/session_service.dart';

import '../helpers/fixtures.dart';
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

  /// 登入頁按「先逛逛」，停在條款頁。
  Future<GuestModeBackend> toTermsAsGuest(WidgetTester tester) async {
    final backend = newBackend();
    await startAtLogin(tester, backend);
    await tapText(tester, '先逛逛');
    expect(find.text('同意《服務條款》'), findsOneWidget);
    return backend;
  }

  group('先逛逛 → 條款 → 首頁', () {
    testWidgets('given 全新使用者 when 按先逛逛並同意兩份條款 then 進首頁，沒有填基本資料或出生日期', (
      tester,
    ) async {
      final backend = await toTermsAsGuest(tester);
      expect(backend.tokenIsGuest, isTrue);
      expect(guestModeController.isGuest, isTrue);

      await tapText(tester, '同意《服務條款》');
      await tapText(tester, '同意《隱私權政策》');

      expect(backend.guestConsented, {'tos', 'privacy'});
      expect(find.textContaining('訪客'), findsWidgets, reason: '首頁問候語要寫訪客');
      expect(find.text('COMPLETE_PROFILE'), findsNothing);
      expect(find.text('BIRTH_DATE'), findsNothing);
      expect(backend.blocked, isEmpty);
    });

    testWidgets('given 訪客在條款頁 then 沒有刪除帳號與下載我的資料，只能返回登入頁', (tester) async {
      await toTermsAsGuest(tester);

      expect(find.text('返回登入頁'), findsOneWidget);
      expect(find.text('不同意，刪除帳號'), findsNothing);
      expect(find.text('下載我的資料'), findsNothing);
    });

    testWidgets('given 訪客在條款頁 when 按返回登入頁 then 回登入頁並清掉本機訪客狀態，不打註銷裝置', (
      tester,
    ) async {
      final backend = await toTermsAsGuest(tester);

      await tapText(tester, '返回登入頁');

      expect(find.text('先逛逛'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      expect(backend.storage.containsKey('session_token'), isFalse);
      expect(backend.storage['is_guest'], isNot('true'));
      expect(guestModeController.isGuest, isFalse);
      expect(
        backend.requests.where((r) => r.url.path.startsWith('/api/devices')),
        isEmpty,
        reason: '訪客沒有註冊過裝置，登出不能打註銷',
      );
    });
  });

  group('重開 App', () {
    /// 訪客已同意條款，關掉 App 前的狀態。
    Future<GuestModeBackend> guestWhoConsented(WidgetTester tester) async {
      final backend = newBackend();
      backend.install();
      await backend.signInAsGuest();
      backend.guestConsented.addAll({'tos', 'privacy'});
      usePhoneSurface(tester);
      return backend;
    }

    testWidgets('given 訪客關掉 App when 重開 then 仍是訪客，直接進首頁', (tester) async {
      final backend = await guestWhoConsented(tester);

      await relaunch(tester, backend);

      expect(guestModeController.isGuest, isTrue);
      expect(find.textContaining('訪客'), findsWidgets);
      expect(find.text('立即簽到'), findsNothing);
      expect(backend.blocked, isEmpty);
    });

    testWidgets('given 訪客 when 離線重開 then 仍是訪客，不當成會員', (tester) async {
      final backend = await guestWhoConsented(tester);
      backend.beforeHandle = (_) async =>
          throw const SocketException('offline');

      await relaunch(tester, backend);

      expect(guestModeController.isGuest, isTrue);
      expect(find.textContaining('訪客'), findsWidgets);
      expect(find.text('立即簽到'), findsNothing);
      expect(backend.storage['session_token'], isNotNull, reason: '離線不該登出');
    });

    testWidgets('given 條款更新 when 訪客重開 then 再次要求同意', (tester) async {
      final backend = await guestWhoConsented(tester);
      backend.guestConsented.clear();

      await relaunch(tester, backend);

      expect(find.text('同意《服務條款》'), findsOneWidget);
      expect(find.text('返回登入頁'), findsOneWidget);
    });

    test('guestModeController.load：鍵為 true 才是訪客，沒有此鍵（舊使用者）視為會員', () async {
      final backend = newBackend()..install();
      guestModeController.setGuest(false);

      backend.storage['is_guest'] = 'true';
      await guestModeController.load();
      expect(guestModeController.isGuest, isTrue);

      backend.storage.remove('is_guest');
      await guestModeController.load();
      expect(
        guestModeController.isGuest,
        isFalse,
        reason: '沒有 is_guest 鍵 = 升級前就登入的會員',
      );

      backend.storage['is_guest'] = 'false';
      await guestModeController.load();
      expect(guestModeController.isGuest, isFalse);
    });
  });

  group('匿名登入失敗', () {
    testWidgets('given 離線 when 按先逛逛 then 登入頁顯示錯誤、不登入；恢復後再按一次就成功', (
      tester,
    ) async {
      final backend = newBackend();
      await startAtLogin(tester, backend);
      backend.guestSignInError = AuthException.network();

      await tapText(tester, '先逛逛');

      expect(find.text('無法連線到伺服器，請檢查網路'), findsOneWidget);
      expect(find.text('先逛逛'), findsOneWidget, reason: '停在登入頁，可再按');
      expect(backend.storage.containsKey('session_token'), isFalse);
      expect(guestModeController.isGuest, isFalse);

      backend.guestSignInError = null;
      await tapText(tester, '先逛逛');

      expect(find.text('同意《服務條款》'), findsOneWidget);
      expect(guestModeController.isGuest, isTrue);
    });
  });

  group('介面契約', () {
    final guestUser = UserModel.fromJson(
      loadSpecFixtureMap('get_api_me_guest.json'),
    );

    test('entryRouteFor：訪客跳過基本資料與出生日期，仍要同意條款；會員照舊', () {
      expect(guestUser.profileCompleted, isFalse);
      expect(guestUser.needsBirthDate, isTrue);

      expect(
        entryRouteFor(guestUser, allConsented: true, isGuest: true),
        '/home',
      );
      expect(
        entryRouteFor(guestUser, allConsented: false, isGuest: true),
        '/terms-consent',
      );
      expect(entryRouteFor(null, allConsented: true, isGuest: true), '/home');
      expect(
        entryRouteFor(guestUser, allConsented: true, isGuest: false),
        '/complete-profile',
      );
    });

    test('LoginResult.isGuest：來自登入回應的 is_guest，缺少時為 false', () {
      expect(
        LoginResult.fromJson(
          loadSpecFixtureMap('post_api_auth_login_guest.json'),
        ).isGuest,
        isTrue,
      );
      expect(LoginResult.fromJson({'is_guest': false}).isGuest, isFalse);
      expect(
        LoginResult.fromJson({'user': <String, dynamic>{}}).isGuest,
        isFalse,
      );
    });
  });
}
