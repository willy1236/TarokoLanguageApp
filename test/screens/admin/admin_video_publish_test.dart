// 重新上架與授權到期日：只有已下架的 YouTube 影片有「上架」、送出中顯示讀取圈、成功就地換成已上架、
// 授權過期顯示後端訊息、404 重抓列表；列表標出到期日；編輯頁只有 YouTube 能改、清除授權到期日。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/models/admin_models.dart';
import 'package:flutter_application_1/screens/admin/admin_videos_screen.dart';
import 'package:flutter_application_1/screens/admin/widgets/admin_widgets.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/widget_test_helpers.dart';

const _videosPath = '/api/admin/videos';

Map<String, dynamic> _video({
  String status = 'archived',
  String source = 'youtube',
  String? licenseUntil,
}) => {
  'id': 7,
  'title': 'Alang 有話想說',
  'category': 'cultural',
  'source': source,
  'status': status,
  'license_until': licenseUntil,
  'created_at': '2026-12-22T00:00:00.000Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;

  void mock(
    Map<String, dynamic> video, {
    FutureOr<http.Response> Function()? publish,
  }) {
    requests = [];
    ApiClient.httpClient = MockClient((r) async {
      requests.add(r);
      switch (r.url.path) {
        case _videosPath:
          return jsonResponse({
            'videos': [video],
            'page_info': {'next_cursor': null, 'has_more': false},
          });
        case '$_videosPath/7/publish':
          return publish!();
        case '$_videosPath/7':
          return jsonResponse({
            'video': {...video, ...jsonDecode(r.body) as Map<String, dynamic>},
          });
        case '/api/admin/categories/videos':
          return jsonResponse(
            loadFixtureMap('get_api_admin_categories_videos.json'),
          );
        case '/api/videos/categories':
          return jsonResponse({'categories': []});
      }
      fail('沒有準備 ${r.method} ${r.url}');
    });
  }

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    CategoryService.reset();
    UserService.clearCache();
  });

  Future<void> openList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const AdminVideosScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
  }

  Finder inRow(String label) =>
      find.descendant(of: find.byType(AdminCard), matching: find.text(label));

  int count(String method, String path) =>
      requests.where((r) => r.method == method && r.url.path == path).length;

  for (final (name, status, source, shown) in [
    ('已下架的 YouTube', 'archived', 'youtube', true),
    ('已下架的自家影片', 'archived', 'hls', false),
    ('已上架的 YouTube', 'ready', 'youtube', false),
  ]) {
    testWidgets('$name：${shown ? '有' : '沒有'}「上架」', (tester) async {
      mock(_video(status: status, source: source));
      await openList(tester);
      await openMenu(tester);
      expect(find.text('上架'), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('上架：送出中顯示讀取圈，成功就地換成已上架', (tester) async {
    final response = Completer<http.Response>();
    mock(_video(), publish: () => response.future);
    await openList(tester);
    await openMenu(tester);
    await tester.tap(find.text('上架'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(inRow('已下架'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('更多操作'), findsNothing);

    response.complete(
      jsonResponse(loadSpecFixtureMap('post_api_admin_videos_publish.json')),
    );
    await tester.pumpAndSettle();
    expect(inRow('已上架'), findsOneWidget);
    expect(inRow('授權至 2027/12/18'), findsOneWidget);
    expect(find.byTooltip('更多操作'), findsOneWidget);
    expect(count('GET', _videosPath), 1, reason: '就地換掉，不重抓');
  });

  testWidgets('授權已到期：列表標示，上架失敗顯示後端訊息、維持已下架', (tester) async {
    const message = '這部影片的授權已到期，請先更新授權到期日再上架';
    mock(
      _video(licenseUntil: '2020-01-01'),
      publish: () => jsonResponse({
        'error': {'code': 'VIDEO_LICENSE_EXPIRED', 'message': message},
      }, status: 409),
    );
    await openList(tester);
    expect(inRow('授權已到期'), findsOneWidget);
    await openMenu(tester);
    await tester.tap(find.text('上架'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(inRow('已下架'), findsOneWidget);
  });

  testWidgets('上架時影片已不存在：重抓列表', (tester) async {
    mock(
      _video(),
      publish: () => jsonResponse({
        'error': {'code': 'VIDEO_NOT_FOUND', 'message': '影片不存在'},
      }, status: 404),
    );
    await openList(tester);
    await openMenu(tester);
    await tester.tap(find.text('上架'));
    await tester.pumpAndSettle();

    expect(find.text('這支影片已不存在'), findsOneWidget);
    expect(count('GET', _videosPath), 2);
  });

  group('編輯授權到期日', () {
    Future<void> openEdit(WidgetTester tester) async {
      await openList(tester);
      await openMenu(tester);
      await tester.tap(find.text('編輯'));
      await tester.pumpAndSettle();
    }

    Future<Map<String, dynamic>> save(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(FilledButton, '儲存'));
      await tester.pumpAndSettle();
      return jsonDecode(requests.singleWhere((r) => r.method == 'PATCH').body)
          as Map<String, dynamic>;
    }

    testWidgets('自家影片沒有這個欄位', (tester) async {
      mock(_video(source: 'hls'));
      await openEdit(tester);
      expect(find.text('授權到期日'), findsNothing);
    });

    testWidgets('過期的可以改選日期，只送 license_until', (tester) async {
      mock(_video(licenseUntil: '2020-01-01'));
      await openEdit(tester);
      await tester.tap(find.text('2020/01/01'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final body = await save(tester);
      expect(body.keys, ['license_until']);
      expect(body['license_until'], matches(r'^\d{4}-\d{2}-\d{2}$'));
      expect(inRow('授權已到期'), findsNothing);
    });

    testWidgets('清除後送 null，列表不再標示', (tester) async {
      mock(_video(licenseUntil: '2099-12-18'));
      await openEdit(tester);
      await tester.tap(find.byTooltip('清除授權到期日'));
      await tester.pumpAndSettle();
      expect(find.text('沒有期限'), findsOneWidget);

      expect(await save(tester), {'license_until': null});
      expect(find.textContaining('授權'), findsNothing);
    });
  });

  test('到期日當天（台灣時間）還沒過期，隔天才算', () {
    final video = AdminVideo.fromJson(_video(licenseUntil: '2027-12-18'));
    expect(
      video.isLicenseExpired(now: DateTime.utc(2027, 12, 18, 15, 59)),
      isFalse,
    );
    expect(video.isLicenseExpired(now: DateTime.utc(2027, 12, 18, 16)), isTrue);
  });
}
