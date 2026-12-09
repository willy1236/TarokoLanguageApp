// 後端交接 2026-12-08 驗收：文章內文連結（A1）、即時連線 close code 4008（A4）。
//
// 只依交接文件的規格寫，不依實作推期望值。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/screens/culture/widgets/article_markdown.dart';
import 'package:flutter_application_1/services/chat_socket_service.dart';

import '../helpers/widget_test_helpers.dart';

class _PushRecorder extends NavigatorObserver {
  final pushed = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route.settings.name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A1 文章內文連結', () {
    final calls = <MethodCall>[];
    var launchResult = true;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');

    setUp(() {
      calls.clear();
      launchResult = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return launchResult;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    Future<void> pumpArticle(WidgetTester tester, String data) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ArticleMarkdown(data: data)),
        ),
      );
    }

    testWidgets('given https 連結 when 點下去 then 用外部瀏覽器開（非 WebView）', (
      tester,
    ) async {
      await pumpArticle(tester, '[族語E樂園](https://klokah.iformosa.com.tw/x)');
      await tester.tap(find.byType(RichText).first);
      await tester.pumpAndSettle();

      expect(calls, hasLength(1));
      expect(calls.single.arguments['url'], 'https://klokah.iformosa.com.tw/x');
      expect(calls.single.arguments['useWebView'], isFalse);
      expect(find.text('無法開啟連結'), findsNothing);
    });

    testWidgets('given http 連結 when 點下去 then 也會開', (tester) async {
      await pumpArticle(tester, '[舊站](http://example.com/a)');
      await tester.tap(find.byType(RichText).first);
      await tester.pumpAndSettle();

      expect(calls, hasLength(1));
      expect(calls.single.arguments['url'], 'http://example.com/a');
      expect(calls.single.arguments['useWebView'], isFalse);
    });

    for (final href in [
      'javascript:alert(1)',
      'file:///etc/passwd',
      'mailto:a@b.c',
    ]) {
      testWidgets('given $href 連結 when 點下去 then 不開', (tester) async {
        await pumpArticle(tester, '[壞連結]($href)');
        await tester.tap(find.byType(RichText).first);
        await tester.pumpAndSettle();

        expect(calls, isEmpty);
      });
    }

    testWidgets('given launchUrl 回 false when 點下去 then 顯示「無法開啟連結」', (
      tester,
    ) async {
      launchResult = false;
      await pumpArticle(tester, '[連結](https://example.com)');
      await tester.tap(find.byType(RichText).first);
      await tester.pumpAndSettle();

      expect(calls, hasLength(1));
      expect(find.text('無法開啟連結'), findsOneWidget);
    });
  });

  group('A4 即時連線 close code 4008', () {
    setUp(stubCommonChannels);
    tearDown(restoreHttp);

    test('given 連線中 when 收到 4008 then 不排重連', () {
      final controller = ChatController();
      addTearDown(controller.dispose);

      controller.debugSimulateClosed(4008, 'too many connections');

      expect(controller.hasPendingReconnect, isFalse);
    });

    testWidgets('given 在某頁 when 收到 4008 then 不導去登入或條款頁', (tester) async {
      final controller = ChatController();
      addTearDown(controller.dispose);
      final observer = _PushRecorder();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [observer],
          routes: {
            '/': (_) => const Text('home'),
            '/login': (_) => const Text('login'),
            '/terms-consent': (_) => const Text('consent'),
          },
        ),
      );
      observer.pushed.clear();

      controller.debugSimulateClosed(4008, 'too many connections');
      await tester.pumpAndSettle();

      expect(observer.pushed, isEmpty);
      expect(find.text('home'), findsOneWidget);
      expect(find.text('login', skipOffstage: false), findsNothing);
      expect(find.text('consent', skipOffstage: false), findsNothing);
    });

    test('對照：given 一般斷線 1006 when 收到 then 仍排重連', () {
      final controller = ChatController();
      addTearDown(controller.dispose);

      controller.debugSimulateClosed(1006, null);

      expect(controller.hasPendingReconnect, isTrue);
    });
  });
}
