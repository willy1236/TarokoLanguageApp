// 訪客模式驗收測試（二）：進去之後能逛什麼、被擋的長什麼樣。
// 依 docs/tickets/2026-12-17_訪客模式_任務拆解.md T-02（含 T-03、T-04 完成後的最終狀態：
// 學習分頁開放、按讚被擋是對話框）。前端先用假後端（test/helpers/guest_mode_backend.dart），
// 假後端對允許清單以外的請求回 403 GUEST_NOT_ALLOWED 並記下來，測試斷言 blocked 為空。
//
// 取代的人工重測：用訪客身分把五個分頁、影片、文章、搜尋、「我的」逐一點過，
// 看有沒有跳出錯誤、有沒有露出會員才有的東西。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/shared/widgets/module_search_bar.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';
import 'package:flutter_application_1/services/session_service.dart';
import 'package:flutter_application_1/shared/widgets/guest_gate.dart';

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

  /// 畫面上不該有任何錯誤字樣：被擋的分頁要的是「登入後可使用」，不是載入失敗。
  void expectNoErrorText() {
    expect(find.textContaining('失敗'), findsNothing);
    expect(find.textContaining('GUEST_NOT_ALLOWED'), findsNothing);
    expect(find.textContaining('登入後才能使用此功能'), findsNothing);
  }

  testWidgets('given 訪客 when 切完五個分頁、進影音與文章詳情 then 所有請求都在允許清單內', (tester) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);

    await tapTab(tester, '學習影音');
    await tapText(tester, '影音');
    await tapText(tester, '文章');
    await tapFinder(tester, find.text('太魯閣族的織布').first, '文章標題');
    expect(backend.countOf('GET', '/api/articles/16'), 1, reason: '詳情有打開');
    navigatorKey.currentState!.pop();
    await pumpFrames(tester);
    await tapTab(tester, '廣場活動');
    await tapTab(tester, '好友');
    await tapTab(tester, '我的');
    await tapText(tester, '視訊配對');
    await tapTab(tester, '首頁');

    expect(backend.blocked, isEmpty, reason: '訪客打了被後端擋下的端點');
    expect(
      backend.calls.where((c) => !c.asGuest),
      isEmpty,
      reason: '全程都是訪客身分，不該用到會員 JWT',
    );
    for (final c in backend.calls) {
      expect(
        GuestModeBackend.guestMayCall(c.method, c.path),
        isTrue,
        reason: '${c.method} ${c.path} 不在允許清單',
      );
    }
  });

  testWidgets('given 訪客 when 逐個看各分頁 then 首頁沒有簽到與小米幣，被擋的分頁顯示登入後可使用', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);

    // 首頁
    expect(find.textContaining('訪客'), findsWidgets);
    expect(find.text('立即簽到'), findsNothing);
    expect(find.text('已簽到'), findsNothing);

    // 學習：最終狀態是開放的，不能被擋。
    await tapTab(tester, '學習影音');
    expect(find.text('登入後可使用'), findsNothing);

    for (final tab in ['廣場活動', '好友']) {
      await tapTab(tester, tab);
      expect(find.text('登入後可使用'), findsOneWidget, reason: '分頁$tab');
      expectNoErrorText();
    }

    await tapTab(tester, '我的');
    await tapText(tester, '視訊配對');
    expect(find.text('登入後可使用'), findsOneWidget, reason: '視訊配對');
    expectNoErrorText();
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客從首頁視訊卡進視訊配對 when 按上方膠囊 then 切得回個人資料，也切得回視訊配對', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);

    await tapText(tester, '視訊');
    expect(find.text('登入後可使用'), findsOneWidget);
    expect(find.text('個人資料'), findsOneWidget, reason: '膠囊還在');

    await tapText(tester, '個人資料');
    expect(find.text('登入後可使用'), findsNothing);
    expect(find.text('顯示模式'), findsWidgets);

    await tapText(tester, '視訊配對');
    expect(find.text('登入後可使用'), findsOneWidget);
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客 when 看「我的」 then 只有顯示模式、關於、條款、聯絡我們，沒有會員專屬項目', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    // 拉高畫面，整頁都建出來，「沒有」才是真的沒有而不是還沒捲到。
    usePhoneSurface(tester, size: const Size(414, 2600));
    await tester.pump();

    await tapTab(tester, '我的');

    for (final shown in ['顯示模式', '關於語見太魯閣', '服務條款與隱私權政策', '聯絡我們／回報不當內容']) {
      expect(find.text(shown), findsOneWidget, reason: shown);
    }
    for (final hidden in ['登出', '刪除帳號', '收件匣', '背包', '商店', '收藏', '使用者回饋問卷']) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客在文章詳情 when 按讚與收藏 then 跳出登入對話框，數字與圖示不變，不送請求', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    await tapTab(tester, '學習影音');
    await tapText(tester, '文章');
    await tapFinder(tester, find.text('太魯閣族的織布').first, '文章標題');
    final likeCount = find.text('5');
    expect(likeCount, findsWidgets);
    final countBefore = likeCount.evaluate().length;

    await tapFinder(tester, find.byIcon(Icons.favorite_border).first, '按讚');

    expect(find.textContaining('登入後才能使用此功能'), findsOneWidget);
    expect(find.text('登入'), findsOneWidget);
    expect(find.text('先不用'), findsOneWidget);
    await tapText(tester, '先不用');
    expect(find.text('先不用'), findsNothing, reason: '對話框關掉');
    expect(find.byIcon(Icons.favorite), findsNothing, reason: '圖示不變');
    expect(find.text('5').evaluate().length, countBefore, reason: '數字不變');

    await tapFinder(tester, find.byIcon(Icons.bookmark_border).first, '收藏');
    expect(find.text('登入'), findsOneWidget);
    await tapText(tester, '先不用');
    expect(find.byIcon(Icons.bookmark), findsNothing, reason: '圖示不變');

    expect(
      backend.requests.where(
        (r) => r.method != 'GET' && r.url.path.startsWith('/api/articles'),
      ),
      isEmpty,
      reason: '按讚與收藏都不該送出請求',
    );
    expect(backend.blocked, isEmpty);
  });

  testWidgets('given 訪客 when 換分類、排序、用搜尋與部落篩選 then 請求帶對應條件，只抓熱門搜尋、不碰搜尋歷史', (
    tester,
  ) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    await tapTab(tester, '學習影音');
    await tapText(tester, '影音');

    await tapFinder(tester, find.text('文化紀錄').first, '影音分類');
    expect(
      backend.callsTo('GET', '/api/videos').last.query['category'],
      'cultural',
    );
    await tapText(tester, '熱門');
    expect(backend.callsTo('GET', '/api/videos').last.query['sort'], 'popular');

    await tapFinder(tester, find.byIcon(Icons.search).first, '搜尋鈕');
    expect(
      backend.callsTo('GET', '/api/search/popular'),
      isNotEmpty,
      reason: '訪客仍看得到熱門搜尋',
    );
    expect(
      backend.callsTo('GET', '/api/search/history'),
      isEmpty,
      reason: '訪客沒有搜尋歷史',
    );

    await tester.enterText(find.byType(TextField).first, '織布');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await pumpFrames(tester, times: 10);
    expect(backend.callsTo('GET', '/api/videos/search').last.query['q'], '織布');
    expect(find.text('織布的故事'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('相關部落'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ModuleSearchFilterRow),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapText(tester, '相關部落');
    await tapText(tester, '測試部落');
    expect(
      backend.callsTo('GET', '/api/videos/search').last.query['tribe_id'],
      '31',
    );

    expect(backend.blocked, isEmpty);
    expect(backend.callsTo('GET', '/api/search/history'), isEmpty);
  });

  testWidgets('given 已建好的訪客畫面 when 訪客狀態被切換 then 舊畫面不重建、不送任何請求', (tester) async {
    final backend = newBackend();
    await startAsGuest(tester, backend);
    await tapTab(tester, '我的');
    final before = backend.requests.length;

    // 身分切換一律靠導頁重建畫面；登入途中舊畫面不能搶先用會員身分載資料。
    guestModeController.setGuest(false);
    await pumpFrames(tester, times: 10);
    await tapTab(tester, '好友');
    await tapTab(tester, '首頁');

    expect(backend.requests.length, before);
    expect(find.text('立即簽到'), findsNothing);
  });

  group('GuestGate 與 blockIfGuest', () {
    testWidgets('given 訪客 then GuestGate 不建立 child；切換身分也不重建，新建一個才換成會員版', (
      tester,
    ) async {
      guestModeController.setGuest(true);
      var built = 0;
      Widget gate(Key key) => MaterialApp(
        home: Scaffold(
          body: GuestGate(
            key: key,
            child: Builder(
              builder: (_) {
                built++;
                return const Text('CHILD');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(gate(const ValueKey('a')));
      expect(find.text('登入後可使用'), findsOneWidget);
      expect(find.text('CHILD'), findsNothing);
      expect(built, 0, reason: '被擋的分頁不建立 child，所以不會打 API');

      guestModeController.setGuest(false);
      await tester.pump();
      expect(find.text('登入後可使用'), findsOneWidget, reason: '只在建立時讀一次');
      expect(built, 0);

      await tester.pumpWidget(gate(const ValueKey('b')));
      expect(find.text('CHILD'), findsOneWidget);
      expect(find.text('登入後可使用'), findsNothing);
    });

    testWidgets('given 會員 then blockIfGuest 回 false 且不跳對話框；訪客回 true 並跳出對話框', (
      tester,
    ) async {
      late bool blocked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => blocked = blockIfGuest(context),
                child: const Text('GO'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('GO'));
      await pumpFrames(tester);
      expect(blocked, isFalse);
      expect(find.text('先不用'), findsNothing);

      guestModeController.setGuest(true);
      await tester.tap(find.text('GO'));
      await pumpFrames(tester);
      expect(blocked, isTrue);
      expect(find.text('登入'), findsOneWidget);
      expect(find.text('先不用'), findsOneWidget);
    });
  });
}
