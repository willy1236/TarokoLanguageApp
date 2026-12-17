import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/main.dart'
    show navigatorKey, scaffoldMessengerKey;
import 'package:flutter_application_1/services/account_lock_controller.dart';

const _utf8Json = {'content-type': 'application/json; charset=utf-8'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ApiClient 內部經由 AuthService.currentToken() 讀取 flutter_secure_storage，
  // 該套件在測試環境沒有原生實作，需 mock method channel 讓它回傳 null（視為未登入）。
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
  });

  tearDown(() => ApiClient.httpClient = http.Client());

  test('delete 離線時轉成 NETWORK_ERROR', () async {
    ApiClient.httpClient = MockClient(
      (_) async => throw const SocketException('offline'),
    );

    expect(
      () => ApiClient.delete('/api/thing'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'NETWORK_ERROR'),
      ),
    );
  });

  test('410 ACCOUNT_PURGED 解析為 isAccountPurged', () {
    final e = ApiException(
      statusCode: 410,
      code: 'ACCOUNT_PURGED',
      message: '',
    );
    expect(e.isAccountPurged, isTrue);
    expect(e.isUnauthorized, isFalse);
  });

  testWidgets('403 ACCOUNT_PENDING_DELETION 導去 /account-pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        routes: {
          '/': (_) => const Text('home'),
          '/account-pending': (_) => const Text('pending'),
          '/terms-consent': (_) => const Text('consent'),
        },
      ),
    );
    ApiClient.httpClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 'ACCOUNT_PENDING_DELETION', 'message': 'x'},
        }),
        403,
      ),
    );

    await tester.runAsync(() async {
      await expectLater(
        ApiClient.get('/api/me'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isAccountPendingDeletion,
            'isAccountPendingDeletion',
            isTrue,
          ),
        ),
      );
    });
    await tester.pumpAndSettle();

    expect(find.text('pending'), findsOneWidget);
    expect(find.text('home'), findsNothing);
  });

  group('403 ACCOUNT_LOCKED', () {
    tearDown(() => accountLockController.setLocked(false));

    testWidgets('切到唯讀模式並顯示統一提示', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const Scaffold(body: Text('home')),
        ),
      );
      ApiClient.httpClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'code': 'ACCOUNT_LOCKED', 'message': '後端訊息'},
          }),
          403,
          headers: _utf8Json,
        ),
      );

      await tester.runAsync(() async {
        await expectLater(
          ApiClient.post('/api/forum/posts/1/like'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.isAccountLocked,
              'isAccountLocked',
              isTrue,
            ),
          ),
        );
      });
      await tester.pump();
      await tester.pump();

      expect(accountLockController.locked, isTrue);
      expect(find.text(readOnlyMessage), findsOneWidget);
      expect(find.text('home'), findsOneWidget);
    });
  });

  test('410 下架內容不當成帳號已刪除', () {
    for (final code in [
      'ARTICLE_ARCHIVED',
      'VIDEO_ARCHIVED',
      'SESSION_ENDED',
    ]) {
      final e = ApiException(statusCode: 410, code: code, message: '');
      expect(e.isAccountPurged, isFalse, reason: code);
    }
  });

  _serviceBusyTests();
}

// 503 SERVICE_BUSY：GET 依 retry_after 自動重送一次，寫入類不重送。
void _serviceBusyTests() {
  http.Response busy() => http.Response(
    jsonEncode({
      'error': {'code': 'SERVICE_BUSY', 'message': '伺服器忙碌中，請稍後再試'},
      'retry_after': 5,
    }),
    503,
    headers: _utf8Json,
  );

  // 重送前等待 = retry_after 秒數 + 0–1 秒隨機值，避免大量裝置同時重送。
  Matcher waits(int seconds) => allOf(
    greaterThanOrEqualTo(Duration(seconds: seconds)),
    lessThan(Duration(seconds: seconds + 1)),
  );

  group('503 SERVICE_BUSY', () {
    final delays = <Duration>[];
    setUp(() {
      delays.clear();
      ApiClient.busyRetryDelay = (d) async => delays.add(d);
    });
    tearDown(() => ApiClient.busyRetryDelay = Future.delayed);

    test('GET 等 retry_after 秒後重送一次，成功就正常回傳', () async {
      var calls = 0;
      ApiClient.httpClient = MockClient((_) async {
        calls++;
        return calls == 1 ? busy() : http.Response(jsonEncode({'ok': 1}), 200);
      });

      expect(await ApiClient.get('/api/levels'), {'ok': 1});
      expect(calls, 2);
      expect(delays, [waits(5)]);
    });

    test('GET 重送仍 503：顯示忙碌訊息，不再重試', () async {
      var calls = 0;
      ApiClient.httpClient = MockClient((_) async {
        calls++;
        return busy();
      });

      await expectLater(
        ApiClient.get('/api/levels'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isServiceBusy, 'isServiceBusy', isTrue)
              .having((e) => e.message, 'message', '伺服器忙碌，請稍後再試')
              .having((e) => e.retryAfter, 'retryAfter', 5),
        ),
      );
      expect(calls, 2);
    });

    for (final method in ['POST', 'PATCH', 'DELETE']) {
      test('$method 不重送，直接顯示忙碌訊息', () async {
        var calls = 0;
        ApiClient.httpClient = MockClient((_) async {
          calls++;
          return busy();
        });

        final future = switch (method) {
          'POST' => ApiClient.post('/api/thing'),
          'PATCH' => ApiClient.patch('/api/thing'),
          _ => ApiClient.delete('/api/thing'),
        };
        await expectLater(
          future,
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              '伺服器忙碌，請稍後再試',
            ),
          ),
        );
        expect(calls, 1);
        expect(delays, isEmpty);
      });
    }
  });
}
