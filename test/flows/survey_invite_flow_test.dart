// 首頁問卷邀請的接線（lib/main.dart 的 _maybeInviteSurvey）。
// 邀請條件本身由 test/acceptance/survey_test.dart 測 SurveyService。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/screens/survey/survey_screen.dart';
import 'package:flutter_application_1/services/app_update/app_update_service.dart';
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
}
