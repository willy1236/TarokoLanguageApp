// 禁言、髒話詞庫、題目回報三個後台畫面。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/screens/admin/admin_mutes_screen.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/widget_test_helpers.dart';

Widget _app(Widget home) =>
    MaterialApp(scaffoldMessengerKey: scaffoldMessengerKey, home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(restoreHttp);

  group('禁言', () {
    testWidgets('列出對象、範圍、來源；解除前二次確認，成功後重抓', (tester) async {
      final mutes = loadSpecFixtureMap('get_api_admin_mutes.json');
      var lifted = false;
      final requests = <String>[];
      ApiClient.httpClient = MockClient((r) async {
        requests.add('${r.method} ${r.url.path}');
        if (r.method == 'POST') {
          lifted = true;
          return jsonResponse({'ok': true, 'id': 31, 'uid': 6});
        }
        return jsonResponse(
          lifted ? {'mutes': (mutes['mutes'] as List).skip(1).toList()} : mutes,
        );
      });

      await tester.pumpWidget(_app(const AdminMutesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('被禁言者'), findsOneWidget);
      expect(
        find.textContaining('FFFF2345', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('檢舉滿門檻', findRichText: true), findsOneWidget);
      expect(find.text('文字類'), findsOneWidget);

      await tester.tap(find.text('解除').first);
      await tester.pumpAndSettle();
      expect(find.text('解除禁言？'), findsOneWidget);
      await tester.tap(find.text('解除').last);
      await tester.pumpAndSettle();

      expect(requests, contains('POST /api/admin/mutes/31/lift'));
      expect(find.text('被禁言者'), findsNothing, reason: '解除後從列表移除');
      expect(find.text('另一位'), findsOneWidget);
    });
  });
}
