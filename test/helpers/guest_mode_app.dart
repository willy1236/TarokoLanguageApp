// 訪客模式驗收測試的共用樣板：把登入頁換成假登入、把訪客相關的測試接縫接到假後端。
// 假後端本身在 guest_mode_backend.dart（不依賴訪客模式的新程式），這裡才碰新介面。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/screens/auth/login_screen.dart';
import 'package:flutter_application_1/services/guest_mode_controller.dart';
import 'package:flutter_application_1/services/session_service.dart';
import 'package:flutter_application_1/shared/widgets/truku_bottom_tab.dart';

import 'flow_test_helpers.dart';
import 'guest_mode_backend.dart';

GuestModeBackend newBackend({
  Set<String>? memberConsented,
  bool memberProfileCompleted = true,
}) => GuestModeBackend(
  setGuest: guestModeController.setGuest,
  memberConsented: memberConsented,
  memberProfileCompleted: memberProfileCompleted,
);

/// 登入頁與基本資料頁換成可斷言的假畫面，其餘都是真的畫面。
Widget guestApp(
  GuestModeBackend backend, {
  String initialRoute = '/splash',
  Map<String, WidgetBuilder> overrides = const {},
}) {
  SessionService.signInAsGuest = backend.signInAsGuest;
  return buildTestApp(
    initialRoute: initialRoute,
    overrides: {
      '/login': (_) => LoginScreen(
        signInWithGoogle: backend.signInMember,
        signInAsGuest: backend.signInAsGuest,
      ),
      '/complete-profile': (_) => fakeRoute('COMPLETE_PROFILE'),
      '/birth-date': (_) => fakeRoute('BIRTH_DATE'),
      ...overrides,
    },
  );
}

/// 啟動頁有 2.5 秒的等待，一定要先把時間推過去。
Future<void> pumpPastSplash(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
  await pumpFrames(tester, times: 10);
}

Future<void> tapFinder(WidgetTester tester, Finder finder, String what) async {
  expect(finder, findsOneWidget, reason: '找不到要點的「$what」');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await pumpFrames(tester, times: 10);
}

Future<void> tapText(WidgetTester tester, String text) =>
    tapFinder(tester, find.text(text), text);

/// 底部導覽列的分頁（「好友」這類字在畫面別處也可能出現）。
Future<void> tapTab(WidgetTester tester, String label) => tapFinder(
  tester,
  find.descendant(of: find.byType(TrukuBottomTab), matching: find.text(label)),
  '分頁$label',
);

/// 已有訪客身分（登入過、條款已同意），直接開在首頁。
Future<void> startAsGuest(
  WidgetTester tester,
  GuestModeBackend backend, {
  bool consented = true,
}) async {
  backend.install();
  await backend.signInAsGuest();
  if (consented) backend.guestConsented.addAll({'tos', 'privacy'});
  usePhoneSurface(tester);
  await tester.pumpWidget(guestApp(backend, initialRoute: '/home'));
  await pumpFrames(tester, times: 10);
}

/// 已登入成會員，直接開在首頁。
Future<void> startAsMember(
  WidgetTester tester,
  GuestModeBackend backend,
) async {
  backend.install();
  await backend.signInMember();
  usePhoneSurface(tester);
  await tester.pumpWidget(guestApp(backend, initialRoute: '/home'));
  await pumpFrames(tester, times: 10);
}

/// 從登入頁開始（沒有任何登入狀態）。
Future<void> startAtLogin(WidgetTester tester, GuestModeBackend backend) async {
  backend.install();
  usePhoneSurface(tester);
  await tester.pumpWidget(guestApp(backend));
  await pumpPastSplash(tester);
}

/// 模擬關掉 App 再開：記憶體裡的全域狀態歸零，只剩手機上的 secure storage，
/// 然後照 main() 的做法先還原訪客狀態再開啟動頁。
Future<void> relaunch(WidgetTester tester, GuestModeBackend backend) async {
  guestModeController.setGuest(false);
  await tester.runAsync(guestModeController.load);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(guestApp(backend));
  await pumpPastSplash(tester);
}

/// 各測試檔 setUp／tearDown 共用：全域單例會跨測試汙染。
void resetGuestGlobals() {
  resetGlobals();
  guestModeController.setGuest(false);
}
