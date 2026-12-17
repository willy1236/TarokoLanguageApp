// 舊使用者補填出生日期（POL-01）：送出後依條款狀態接續、已填過直接放行、
// 不合法顯示後端訊息、不能返回。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:flutter_application_1/screens/auth/birth_date_screen.dart';
import 'package:flutter_application_1/services/user_service.dart';
import 'package:flutter_application_1/shared/widgets/confirm_dialog.dart';

import '../helpers/birth_date_test_helpers.dart';
import '../helpers/fixtures.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  // 後端 POL-01 未部署，回應依規格 00_核心與認證.md §2.4c 手寫：完整 user 物件。
  Map<String, dynamic> filledMe() => loadFixtureMap('get_api_me.json')
    ..['birth_date'] = '2000-01-15'
    ..['needs_birth_date'] = false;

  late List<http.Request> requests;

  Future<void> open(WidgetTester tester, Map<String, Object?> routes) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    requests = [];
    installMockClient(routes, onRequest: requests.add);
    await tester.pumpWidget(
      MaterialApp(
        home: const BirthDateScreen(),
        routes: {
          '/home': (_) => const Text('HOME'),
          '/terms-consent': (_) => const Text('TERMS'),
          '/login': (_) => const Text('LOGIN'),
        },
      ),
    );
  }

  testWidgets('送出成功但條款未同意 → 條款頁', (tester) async {
    await open(tester, {
      '/api/me/birth-date': filledMe(),
      '/api/terms': loadFixtureMap('get_api_terms.json')
        ..['all_consented'] = false,
    });
    await pickBirthDate(tester);

    await tester.tap(find.text('送　出'));
    await tester.pumpAndSettle();
    await confirmBirthDateDialog(tester);

    expect(find.text('TERMS'), findsOneWidget);
  });

  testWidgets('409 已填過 → 重抓 /api/me 直接放行', (tester) async {
    await open(tester, {
      '/api/me/birth-date': errorResponse(
        'BIRTH_DATE_ALREADY_SET',
        status: 409,
      ),
      '/api/me': filledMe(),
      '/api/terms': loadFixtureMap('get_api_terms.json'),
    });
    await pickBirthDate(tester);

    await tester.tap(find.text('送　出'));
    await tester.pumpAndSettle();
    await confirmBirthDateDialog(tester);

    expect(requests.map((r) => r.url.path), contains('/api/me'));
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('確認框蓋上前送出被觸發兩次：只跳一個確認框、只送一次', (tester) async {
    await open(tester, {
      '/api/me/birth-date': filledMe(),
      '/api/terms': loadFixtureMap('get_api_terms.json'),
    });
    await pickBirthDate(tester);

    // 實體點擊在 push 確認框時會被 Navigator 吸收到下一幀；鍵盤、無障礙
    // 等直接觸發 onPressed 的路徑沒有這層保護，這裡直接連呼兩次重現。
    final submit = tester
        .widget<ElevatedButton>(
          find.ancestor(
            of: find.text('送　出'),
            matching: find.byType(ElevatedButton),
          ),
        )
        .onPressed!;
    submit();
    submit();
    await tester.pumpAndSettle();

    expect(find.byType(AppDialog), findsOneWidget);
    await confirmBirthDateDialog(tester);
    expect(find.byType(AppDialog), findsNothing);
    expect(
      requests.where((r) => r.url.path == '/api/me/birth-date'),
      hasLength(1),
    );
  });

  testWidgets('不能用返回鍵離開', (tester) async {
    await open(tester, const {});

    final popped = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(popped, isTrue);
    expect(find.byType(BirthDateScreen), findsOneWidget);
  });
}
