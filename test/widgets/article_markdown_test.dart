// 文章內文的連結：只開 http／https，用外部瀏覽器開，開不了時提示。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/screens/culture/widgets/article_markdown.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('articleLinkUri', () {
    test('http／https 放行', () {
      expect(
        articleLinkUri('https://klokah.iformosa.com.tw/culture/learn/12'),
        Uri.parse('https://klokah.iformosa.com.tw/culture/learn/12'),
      );
      expect(articleLinkUri('http://example.com'), isNotNull);
    });

    test('其他 scheme、相對路徑、空值一律擋下', () {
      for (final href in [
        null,
        '',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'mailto:a@b.c',
        'ftp://example.com/file',
        'intent://scan/#Intent;end',
        '/relative/path',
        'https://',
      ]) {
        expect(articleLinkUri(href), isNull, reason: '$href');
      }
    });
  });

  testWidgets('點內文連結開外部瀏覽器，開不了時提示', (tester) async {
    final calls = <MethodCall>[];
    var result = true;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return result;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ArticleMarkdown(
            data: '[前往族語E樂園：文化篇第 12 課](https://klokah.iformosa.com.tw/culture/learn/12)',
          ),
        ),
      ),
    );
    final link = find.byType(RichText).first;
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(
      calls.single.arguments['url'],
      'https://klokah.iformosa.com.tw/culture/learn/12',
    );
    expect(calls.single.arguments['useWebView'], isFalse);
    expect(find.text('無法開啟連結'), findsNothing);

    result = false;
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('無法開啟連結'), findsOneWidget);
  });

  testWidgets('javascript: 連結不呼叫 url_launcher', (tester) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ArticleMarkdown(data: '[壞連結](javascript:alert(1))'),
        ),
      ),
    );
    await tester.tap(find.byType(RichText).first);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.text('無法開啟連結'), findsNothing);
  });
}
