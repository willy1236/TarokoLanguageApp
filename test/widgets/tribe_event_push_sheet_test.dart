// 收件匣齒輪 → 部落新活動推播開關。進頁面不查設定，打開底板才 GET。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/screens/inbox/inbox_screen.dart';

import '../helpers/widget_test_helpers.dart';

const _settingsPath = '/api/me/notification-settings';

/// 收件匣本身用到的端點；這支測的是推播設定，內容給空的就好。
final _inboxRoutes = <String, Map<String, dynamic>>{
  '/api/inbox': {
    'items': <dynamic>[],
    'unread': {'total': 0},
    'page_info': {'next_cursor': null, 'has_more': false},
  },
  '/api/notifications/summary': {'total': 0},
  '/api/shop/items': {'items': <dynamic>[]},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> seen;

  setUp(() {
    stubCommonChannels();
    seen = [];
  });
  tearDown(restoreHttp);

  void install(Map<String, Object?> settingsByMethod) {
    ApiClient.httpClient = MockClient((request) async {
      seen.add(request);
      final inbox = _inboxRoutes[request.url.path];
      if (inbox != null) return jsonResponse(inbox);
      if (request.url.path != _settingsPath) {
        fail('沒有準備 ${request.method} ${request.url.path} 的假回應');
      }
      final route = settingsByMethod[request.method];
      if (route is Future<http.Response> Function()) return route();
      return route is http.Response ? route : jsonResponse(route);
    });
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byTooltip('推播設定'));
    await tester.pumpAndSettle();
  }

  Switch switchOf(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch));

  testWidgets('PATCH 失敗時開關復原並提示', (tester) async {
    install({
      'GET': {'tribe_events': true},
      'PATCH': errorResponse('INTERNAL_ERROR', status: 500),
    });
    await tester.pumpWidget(wrapScreen(const InboxScreen()));
    await tester.pumpAndSettle();
    await openSheet(tester);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(switchOf(tester).value, isTrue);
    expect(find.text('儲存失敗，請稍後再試'), findsOneWidget);
  });
}
