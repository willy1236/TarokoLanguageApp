// 首頁問卷邀請的接線（lib/main.dart 的 _maybeInviteSurvey）。
// 邀請條件本身由 test/acceptance/survey_test.dart 測 SurveyService。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/screens/survey/survey_screen.dart';
import 'package:flutter_application_1/services/app_update/app_update_service.dart';
import 'package:flutter_application_1/services/app_update/app_version.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/survey_service.dart';

import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

const _dialogTitle = '邀請你填寫回饋問卷';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final originalLoader = SurveyService.endpointLoader;
  final originalUserId = SurveyService.userIdProvider;
  late String hash;

  setUp(() {
    stubCommonChannels(token: 'test-token');
    resetGlobals();
    CategoryService.reset();
    SurveyService.userIdProvider = () => 'invitee';
    SurveyService.endpointLoader = () async => 'https://example.test/exec';
    hash = SurveyService.respondentHash('invitee');
    // 已累計兩天，這次進首頁就是第三天。
    SharedPreferences.setMockInitialValues({
      'survey_days_$hash': <String>['2026-01-01', '2026-01-02'],
    });
  });

  tearDown(() {
    SurveyService.endpointLoader = originalLoader;
    SurveyService.userIdProvider = originalUserId;
    AppUpdateService.available.value = null;
    AppUpdateService.launchCheck = null;
    restoreHttp();
    resetGlobals();
  });

  Future<void> openHome(WidgetTester tester) async {
    installMockClient({
      '/api/me': {
        'uid': 1,
        'display_name': '測試使用者',
        'created_at': '2026-01-01T00:00:00Z',
        'birth_date': '1990-01-01',
        'profile_completed': true,
      },
      '/api/shop/items': {'items': <dynamic>[]},
      '/api/checkin/status': {'checked_in_today': false},
      '/api/notifications/summary': <String, dynamic>{},
      '/api/levels': {'levels': <dynamic>[]},
      '/api/videos': {'videos': <dynamic>[], 'total': 0},
      '/api/articles': {'articles': <dynamic>[], 'total': 0},
      '/api/events': {'events': <dynamic>[], 'total': 0},
      '/api/forum/boards': {'boards': <dynamic>[]},
      '/api/friends': {'friends': <dynamic>[]},
      '/api/friends/requests': {'requests': <dynamic>[]},
      '/api/friends/messages': {'conversations': <dynamic>[]},
      '/api/forum/posts': {'posts': <dynamic>[], 'total': 0},
      '/api/events/categories': {'categories': <dynamic>[]},
      '/api/articles/categories': {'categories': <dynamic>[]},
      '/api/videos/categories': {'categories': <dynamic>[]},
    });
    usePhoneSurface(tester);
    await tester.pumpWidget(buildTestApp(initialRoute: '/home'));
    await pumpFrames(tester, times: 10);
  }

  Future<void> resume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await pumpFrames(tester, times: 10);
  }

  Future<bool> invited() async =>
      (await SharedPreferences.getInstance()).getBool('survey_invited_$hash') ??
      false;

  testWidgets('條件滿足時跳邀請，按「填寫問卷」開問卷頁，之後不再跳', (tester) async {
    await openHome(tester);
    expect(find.text(_dialogTitle), findsOneWidget);
    expect(find.text('不用了'), findsOneWidget);

    await tester.tap(find.text('填寫問卷'));
    await pumpFrames(tester, times: 10);
    expect(find.byType(SurveyScreen), findsOneWidget);
    expect(find.text(_dialogTitle), findsNothing);

    navigatorKey.currentState!.pop();
    await pumpFrames(tester, times: 10);
    await resume(tester);
    expect(find.text(_dialogTitle), findsNothing);
  });

  testWidgets('按「不用了」關閉邀請、不開問卷，之後不再跳', (tester) async {
    await openHome(tester);
    await tester.tap(find.text('不用了'));
    await pumpFrames(tester, times: 10);
    expect(find.text(_dialogTitle), findsNothing);
    expect(find.byType(SurveyScreen), findsNothing);

    await resume(tester);
    expect(find.text(_dialogTitle), findsNothing);
  });

  testWidgets('首頁上疊著其他畫面時不跳，回首頁後下次才跳', (tester) async {
    final url = Completer<String>();
    SurveyService.endpointLoader = () => url.future;
    await openHome(tester);

    unawaited(
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      ),
    );
    await pumpFrames(tester, times: 10);
    url.complete('https://example.test/exec');
    await pumpFrames(tester, times: 10);
    expect(find.text(_dialogTitle), findsNothing);
    expect(await invited(), isFalse);

    navigatorKey.currentState!.pop();
    await pumpFrames(tester, times: 10);
    await resume(tester);
    expect(find.text(_dialogTitle), findsOneWidget);
  });

  testWidgets('等版本更新檢查完成；有更新提示時不跳，提示關掉後下次才跳', (tester) async {
    final check = Completer<void>();
    AppUpdateService.launchCheck = check.future;
    await openHome(tester);
    expect(find.text(_dialogTitle), findsNothing);

    AppUpdateService.available.value = AvailableUpdate(
      version: AppVersion.tryParse('9.0.0+99')!,
      url: null,
      required: true,
    );
    check.complete();
    await pumpFrames(tester, times: 10);
    expect(find.text(_dialogTitle), findsNothing);
    expect(await invited(), isFalse);

    AppUpdateService.dismiss();
    await resume(tester);
    expect(find.text(_dialogTitle), findsOneWidget);
  });
}
