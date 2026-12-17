// 訪客模式驗收測試（五）：訪客失效後自動換新、會員 401 照舊。
// 依 docs/tickets/2026-12-17_訪客模式_任務拆解.md T-05 的前端驗收條件
// （每日清除是後端，不在這裡）。
//
// 取代的人工重測：等訪客帳號被清掉（或手動刪掉）再開 App／繼續操作，看會不會
// 卡在「登入已過期」；換新失敗時看會不會反覆重試。

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/services/auth_service.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';
import 'package:flutter_application_1/services/session_service.dart';

import '../helpers/flow_test_helpers.dart';
import '../helpers/guest_mode_app.dart';
import '../helpers/guest_mode_backend.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final realSignInAsGuest = SessionService.signInAsGuest;
  final realRefresh = SessionService.refreshSession;
  final realDeleteLocal = SessionService.deleteLocalToken;
  final realUnregister = SessionService.unregisterDeviceToken;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetGuestGlobals();
    CategoryService.reset();
    // 測試環境沒有 FCM；強制登出只需要刪本機 token。
    SessionService.deleteLocalToken = () async {};
    SessionService.unregisterDeviceToken = () async {};
  });
  tearDown(() {
    restoreHttp();
    resetGuestGlobals();
    SessionService.signInAsGuest = realSignInAsGuest;
    SessionService.refreshSession = realRefresh;
    SessionService.deleteLocalToken = realDeleteLocal;
    SessionService.unregisterDeviceToken = realUnregister;
  });

  /// 觸發一次會 401 的操作（任何一支 API 都行）。
  Future<void> poke(WidgetTester tester, {bool pastSplash = true}) async {
    ApiClient.get('/api/videos').then<void>((_) {}, onError: (Object _) {});
    await pumpFrames(tester, times: 15);
    if (pastSplash) {
      await tester.pump(const Duration(seconds: 3));
      await pumpFrames(tester, times: 10);
    }
  }

  group('使用中 401', () {
    testWidgets('given 訪客被清除 when 操作時回 401 then 自動換新訪客、導回啟動流程重新同意條款，不顯示登入已過期', (
      tester,
    ) async {
      final backend = newBackend();
      await startAsGuest(tester, backend);
      backend.purgeGuests();

      await poke(tester);

      expect(backend.guestSignIns, 2, reason: '換新一次');
      expect(backend.tokenIsGuest, isTrue);
      expect(guestModeController.isGuest, isTrue);
      expect(find.text('登入已過期，請重新登入'), findsNothing);
      expect(find.text('同意《服務條款》'), findsOneWidget, reason: '新訪客要重新同意');
    });

    testWidgets('given 訪客被清除 when 自動換新失敗 then 回登入頁且不反覆重試', (tester) async {
      final backend = newBackend();
      await startAsGuest(tester, backend);
      backend.purgeGuests();
      backend.guestSignInError = AuthException.network();

      await poke(tester);
      await poke(tester);

      expect(find.text('先逛逛'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      expect(backend.guestSignIns, 2, reason: '只試一次（第 1 次是最初登入）');
      expect(backend.storage.containsKey('session_token'), isFalse);
      expect(guestModeController.isGuest, isFalse);
    });

    testWidgets('given 會員 JWT 失效 when 操作 then 照舊回登入頁並提示登入已過期，不建立訪客', (
      tester,
    ) async {
      final backend = newBackend();
      await startAsMember(tester, backend);
      backend.revokeMemberTokens();

      await poke(tester, pastSplash: false);

      expect(find.text('Google'), findsOneWidget);
      expect(find.text('登入已過期，請重新登入'), findsOneWidget);
      expect(backend.guestSignIns, 0);
      expect(backend.storage.containsKey('session_token'), isFalse);
    });
  });

  group('啟動時', () {
    testWidgets(
      'given 訪客被清除 when 重開且 /account/status 的 401 先到 then 仍換新成一個新訪客並重新同意條款',
      (tester) async {
        final backend = newBackend();
        backend.install();
        await backend.signInAsGuest();
        backend.guestConsented.addAll({'tos', 'privacy'});
        backend.purgeGuests();
        // status 立刻回 401（先清掉訪客狀態），/me 晚一點才回 401。
        backend.beforeHandle = (r) async {
          if (r.url.path == '/api/me') {
            await Future<void>.delayed(const Duration(milliseconds: 600));
          }
        };
        usePhoneSurface(tester);

        await relaunch(tester, backend);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(seconds: 1));
        await pumpFrames(tester, times: 20);

        expect(backend.guestSignIns, 2, reason: '只換新一次，不重複');
        expect(guestModeController.isGuest, isTrue);
        expect(find.text('同意《服務條款》'), findsOneWidget);
        expect(find.text('立即簽到'), findsNothing);
        expect(find.text('登入已過期，請重新登入'), findsNothing);
        expect(find.text('Google'), findsNothing, reason: '不能被導去登入頁');
      },
    );

    group('SessionService.restore（JWT 已過期、續期被拒絕）', () {
      final past = DateTime.now()
          .subtract(const Duration(days: 1))
          .toIso8601String();

      Future<GuestModeBackend> expiredGuest({required bool guest}) async {
        final backend = newBackend()..install();
        backend.storage['session_token'] = 'old';
        backend.storage['session_expires_at'] = past;
        if (guest) backend.storage['is_guest'] = 'true';
        await guestModeController.load();
        SessionService.refreshSession = () async => RefreshOutcome.rejected;
        SessionService.clearAuth = () async => backend.storage.clear();
        return backend;
      }

      tearDown(() => SessionService.clearAuth = AuthService.signOut);

      test('訪客：登出後呼叫一次 signInAsGuest，成功回 loggedIn', () async {
        final backend = await expiredGuest(guest: true);
        SessionService.signInAsGuest = backend.signInAsGuest;

        expect(await SessionService.restore(), RestoreResult.loggedIn);
        expect(backend.guestSignIns, 1);
        expect(guestModeController.isGuest, isTrue);
      });

      test('訪客：換新失敗回 loggedOut，只試一次', () async {
        final backend = await expiredGuest(guest: true);
        backend.guestSignInError = AuthException('登入失敗');
        SessionService.signInAsGuest = backend.signInAsGuest;

        expect(await SessionService.restore(), RestoreResult.loggedOut);
        expect(backend.guestSignIns, 1);
      });

      test('會員：照舊回 loggedOut，不建立訪客', () async {
        final backend = await expiredGuest(guest: false);
        SessionService.signInAsGuest = backend.signInAsGuest;

        expect(await SessionService.restore(), RestoreResult.loggedOut);
        expect(backend.guestSignIns, 0);
      });
    });
  });
}
