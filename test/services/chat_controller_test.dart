// ChatController 的連線狀態機：登出時的重設、重連間隔，以及 4003 導去條款頁。
//
// 不真的連 WebSocket：用 debugSimulateClosed 模擬斷線，或注入必定連不上的
// 假連線，只驗狀態。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_socket_channel/adapter_web_socket_channel.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/services/chat_socket_service.dart';

import '../helpers/widget_test_helpers.dart';

void main() {
  group('4003 未同意條款', () {
    setUp(stubCommonChannels);
    tearDown(restoreHttp);

    testWidgets('即時連線 4003 與 REST CONSENT_REQUIRED 同時發生：只疊一層條款頁', (
      tester,
    ) async {
      final controller = ChatController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          routes: {
            '/': (_) => const Text('home'),
            '/terms-consent': (_) => const Text('consent'),
          },
        ),
      );
      ApiClient.httpClient = MockClient(
        (_) async => http.Response(
          '{"error":{"code":"CONSENT_REQUIRED","message":"x"}}',
          403,
        ),
      );

      controller.debugSimulateClosed(4003, 'consent required');
      await tester.runAsync(() async {
        await expectLater(
          ApiClient.get('/api/me'),
          throwsA(isA<ApiException>()),
        );
      });
      await tester.pumpAndSettle();

      expect(find.text('consent', skipOffstage: false), findsOneWidget);
      // 4003 不重連：同意後由首頁重新 connect。
      expect(controller.hasPendingReconnect, isFalse);

      // 關掉之後再收到 4003 仍會再開。
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      controller.debugSimulateClosed(4003, 'consent required');
      await tester.pumpAndSettle();
      expect(find.text('consent'), findsOneWidget);
    });
  });

  group('連線失敗', () {
    const storageChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );

    void stubTokenRead(Future<Object?> Function() read) {
      final messenger =
          TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storageChannel, (_) => read());
      addTearDown(
        () => messenger.setMockMethodCallHandler(storageChannel, null),
      );
    }

    test('WebSocket 連不上：排重連，且不漏出未處理的例外', () async {
      stubTokenRead(() async => 'token');
      final controller = ChatController(
        openChannel: (_) => AdapterWebSocketChannel(
          Future.error(const SocketException('Failed host lookup')),
        ),
      );
      final uncaught = <Object>[];

      await runZonedGuarded(() async {
        await controller.connect();
        await pumpEventQueue();
      }, (error, _) => uncaught.add(error));

      expect(controller.hasPendingReconnect, isTrue);
      expect(controller.reconnectAttempts, 1);
      expect(uncaught, isEmpty);
      controller.dispose();
    });

    test('iOS 鎖定時 Keychain 讀不到 token：不丟例外，排重連', () async {
      stubTokenRead(() async => throw PlatformException(code: '-25308'));
      final controller = ChatController();

      await controller.connect();

      expect(controller.hasPendingReconnect, isTrue);
      controller.dispose();
    });

    test('讀 token 途中已登出：讀取失敗也不重連', () async {
      final read = Completer<Object?>();
      stubTokenRead(() => read.future);
      final controller = ChatController();

      final connecting = controller.connect();
      controller.disconnect();
      read.completeError(PlatformException(code: '-25308'));
      await connecting;

      expect(controller.hasPendingReconnect, isFalse);
      controller.dispose();
    });
  });

  group('ChatController.reconnectDelaySeconds', () {
    test('次數 5、63、100 時都是 30 秒，不會溢位成零間隔', () {
      for (final attempts in [5, 63, 100]) {
        expect(ChatController.reconnectDelaySeconds(attempts), 30);
      }
    });
  });
}
