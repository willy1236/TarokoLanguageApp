// T-01 驗收測試：TrukuErrorView.kidsCopy。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/shared/widgets/async_state_view.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

ApiException get _unauthorized =>
    ApiException(statusCode: 401, code: 'UNAUTHORIZED', message: 'x');

void main() {
  group('kidsCopy: true', () {
    testWidgets('given 401 when 顯示 then 「要先登入喔」', (tester) async {
      await tester.pumpWidget(
        _wrap(TrukuErrorView(error: _unauthorized, kidsCopy: true)),
      );

      expect(find.text('要先登入喔'), findsOneWidget);
      expect(find.text('請先登入'), findsNothing);
    });

    testWidgets('given 非 ApiException 且沒給 fallback when 顯示 then 「載入不出來，等一下再試試」', (tester) async {
      await tester.pumpWidget(
        _wrap(TrukuErrorView(error: StateError('boom'), kidsCopy: true)),
      );

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
      expect(find.text('載入失敗，請稍後再試'), findsNothing);
      expect(find.textContaining('boom'), findsNothing);
    });

    testWidgets('given 沒有 error 也沒有 message when 顯示 then 「載入不出來，等一下再試試」', (tester) async {
      await tester.pumpWidget(_wrap(const TrukuErrorView(kidsCopy: true)));

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
    });

    testWidgets('given 呼叫端明確給 fallback when 顯示 then 用呼叫端的 fallback', (tester) async {
      await tester.pumpWidget(
        _wrap(
          TrukuErrorView(
            error: StateError('boom'),
            kidsCopy: true,
            fallback: '自訂提示',
          ),
        ),
      );

      expect(find.text('自訂提示'), findsOneWidget);
      expect(find.text('載入不出來，等一下再試試'), findsNothing);
    });

    testWidgets('given 呼叫端給 message when 顯示 then 仍顯示 message', (tester) async {
      await tester.pumpWidget(
        _wrap(const TrukuErrorView(message: '這是訊息', kidsCopy: true)),
      );

      expect(find.text('這是訊息'), findsOneWidget);
    });

    testWidgets('given 後端 ApiException 訊息 when 顯示 then 仍顯示後端訊息', (tester) async {
      await tester.pumpWidget(
        _wrap(
          TrukuErrorView(
            error: ApiException(statusCode: 500, code: 'X', message: '伺服器忙碌'),
            kidsCopy: true,
          ),
        ),
      );

      expect(find.text('伺服器忙碌'), findsOneWidget);
    });
  });

  group('kidsCopy 預設 false', () {
    testWidgets('given 401 when 顯示 then 維持「請先登入」', (tester) async {
      await tester.pumpWidget(_wrap(TrukuErrorView(error: _unauthorized)));

      expect(find.text('請先登入'), findsOneWidget);
      expect(find.text('要先登入喔'), findsNothing);
    });

    testWidgets('given 非 ApiException 且沒給 fallback when 顯示 then 維持「載入失敗，請稍後再試」', (tester) async {
      await tester.pumpWidget(_wrap(TrukuErrorView(error: StateError('boom'))));

      expect(find.text('載入失敗，請稍後再試'), findsOneWidget);
      expect(find.text('載入不出來，等一下再試試'), findsNothing);
    });

    testWidgets('given 明確傳 kidsCopy: false when 顯示 then 與預設相同', (tester) async {
      await tester.pumpWidget(
        _wrap(TrukuErrorView(error: _unauthorized, kidsCopy: false)),
      );

      expect(find.text('請先登入'), findsOneWidget);
    });

    testWidgets('given 給 fallback when 顯示 then 用呼叫端的 fallback', (tester) async {
      await tester.pumpWidget(
        _wrap(TrukuErrorView(error: StateError('boom'), fallback: '載入失敗')),
      );

      expect(find.text('載入失敗'), findsOneWidget);
    });
  });
}
