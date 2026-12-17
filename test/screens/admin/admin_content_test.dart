// 文章表單、文章詳情的管理員操作、發布條款。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart' show scaffoldMessengerKey;
import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/admin/admin_article_form_screen.dart';
import 'package:flutter_application_1/screens/admin/admin_error.dart';
import 'package:flutter_application_1/screens/admin/admin_terms_publish_screen.dart';
import 'package:flutter_application_1/screens/culture/article_detail_screen.dart';
import 'package:flutter_application_1/services/article_refresh_notifier.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/widget_test_helpers.dart';

Widget _host(Widget Function() screen, List<Object?> result) => MaterialApp(
  scaffoldMessengerKey: scaffoldMessengerKey,
  home: Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () async =>
            result.add(await pushAdmin<bool>(context, screen())),
        child: const Text('開啟'),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('開啟'));
  await tester.pumpAndSettle();
}

/// 表單是 lazy ListView，預設視窗放不下所有欄位；拉高才找得到下方的欄位。
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _login(String role) {
  UserService.currentUid = 1;
  UserService.cacheUser(
    UserModel(uid: 1, email: '', createdAt: DateTime(2026), role: role),
  );
}

final _article = {
  'id': 1,
  'title': '太魯閣族的織布',
  'category': 'cultural',
  'content_md': '# 織布\n\n這是內文。',
  'summary': '關於織布的故事',
  'cover_image_url': 'https://example.com/cover.jpg',
  'like_count': 1,
  'is_liked': false,
  'is_bookmarked': false,
  'view_count': 10,
  'published_at': '2026-09-01T00:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(stubCommonChannels);
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
    CategoryService.reset();
  });

  group('文章表單', () {
    const adminCategories = '/api/admin/categories/articles';
    const appCategories = '/api/articles/categories';
    Map<String, dynamic> categoryList() =>
        loadFixtureMap('get_api_admin_categories_articles.json');

    /// 每個請求的 `METHOD path`，用來數前台分類快取有沒有被刷新。
    late List<String> calls;

    void mockCreate({
      void Function(Map<String, dynamic>)? onBody,
      Object? response,
      Object? categories,
    }) {
      calls = [];
      installMockClient(
        {
          '/api/tribes': {'tribes': <Object>[]},
          '/api/admin/articles': response ?? {'id': 9},
          adminCategories: categories ?? categoryList(),
          appCategories: loadFixtureMap('get_api_articles_categories.json'),
        },
        onRequest: (r) {
          calls.add('${r.method} ${r.url.path}');
          if (r.method == 'POST') {
            onBody?.call(jsonDecode(r.body) as Map<String, dynamic>);
          }
        },
      );
    }

    testWidgets('發布：一次呼叫、成功後關閉並回報變動', (tester) async {
      _tall(tester);
      final result = <Object?>[];
      Map<String, dynamic>? sent;
      mockCreate(onBody: (b) => sent = b);
      await tester.pumpWidget(
        _host(() => const AdminArticleFormScreen(), result),
      );
      await _open(tester);
      final revision = ArticleRefreshNotifier.revision.value;

      await tester.enterText(find.widgetWithText(TextField, '標題（必填）'), '新文章');
      await tester.enterText(
        find.widgetWithText(TextField, '內文（Markdown，必填）'),
        '# 內文',
      );
      await tester.tap(find.text('發布'));
      await tester.pumpAndSettle();

      expect(ArticleRefreshNotifier.revision.value, revision + 1);
      expect(sent?['status'], 'published');
      expect(sent?['category'], 'tribal_intro');
      expect(find.text('已發布'), findsOneWidget);
      expect(result, [true]);
    });
  });

  group('文章詳情的管理員操作', () {
    void mockDetail({void Function(String)? onCall}) {
      installMockClient({
        '/api/articles/1': _article,
        '/api/admin/articles/1/archive': {'id': 1},
        '/api/admin/articles/1/publish': {'id': 1},
      }, onRequest: (r) => onCall?.call('${r.method} ${r.url.path}'));
    }

    Future<void> openDetail(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => const ArticleDetailScreen(articleId: 1),
                  ),
                ),
                child: const Text('開文章'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('開文章'));
      await tester.pumpAndSettle();
    }

    testWidgets('下架：二次確認並提示找不回、成功後關閉詳情並通知列表重抓；可復原', (tester) async {
      _login('admin');
      final calls = <String>[];
      mockDetail(onCall: calls.add);
      final revision = ArticleRefreshNotifier.revision.value;
      await openDetail(tester);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下架'));
      await tester.pumpAndSettle();
      expect(find.textContaining('無法在 App 內找回'), findsOneWidget);
      await tester.tap(find.text('下架').last);
      await tester.pumpAndSettle();

      expect(calls, contains('POST /api/admin/articles/1/archive'));
      expect(find.text('開文章'), findsOneWidget, reason: '詳情頁已關閉');
      expect(ArticleRefreshNotifier.revision.value, revision + 1);

      await tester.tap(find.text('復原'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /api/admin/articles/1/publish'));
      expect(find.text('已重新發布'), findsOneWidget);
      expect(ArticleRefreshNotifier.revision.value, revision + 2);
    });
  });

  group('發布條款', () {
    Map<String, dynamic> doc(String type, int version, String title) => {
      'document': {
        'doc_type': type,
        'version': version,
        'title': title,
        'content_md': '舊全文',
        'published_at': '2026-09-01T00:00:00Z',
        'consented': true,
        'consented_version': version,
      },
      'all_consented': true,
    };

    testWidgets('發布前明寫要重新同意；成功後顯示新版本號', (tester) async {
      Map<String, dynamic>? sent;
      installMockClient(
        {
          '/api/terms/tos': doc('tos', 4, '服務條款'),
          '/api/admin/terms': {'id': 1, 'doc_type': 'tos', 'version': 5},
        },
        onRequest: (r) {
          if (r.method == 'POST') {
            sent = jsonDecode(r.body) as Map<String, dynamic>;
          }
        },
      );
      final result = <Object?>[];
      await tester.pumpWidget(
        _host(() => const AdminTermsPublishScreen(), result),
      );
      await _open(tester);
      await tester.enterText(
        find.widgetWithText(TextField, '全文（Markdown，貼上）'),
        '# 新條款',
      );

      await tester.tap(find.text('發布'));
      await tester.pumpAndSettle();
      expect(find.textContaining('所有使用者下次使用都要重新同意'), findsOneWidget);
      expect(sent, isNull, reason: '確認前不送出');
      await tester.tap(find.text('發布').last);
      await tester.pumpAndSettle();

      expect(sent, {'doc_type': 'tos', 'title': '服務條款', 'content_md': '# 新條款'});
      expect(find.textContaining('第 5 版'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(result, [true]);
    });
  });
}
