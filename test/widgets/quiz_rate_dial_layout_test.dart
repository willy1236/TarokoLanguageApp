// 題卡播放列與語速彈出面板在窄螢幕與放大系統字級下不溢出。
// 預設字級的 360dp 已由 quiz_playback_rate_test 涵蓋，這裡補放大字級：
// 精簡模式的字級上限是 1.5，一般與兒童模式是 1.15（見 AppTypography.clampTextScaler）。
// 語速小按鈕以文字「N.Nx」尋找，不依賴私有類別或 Key。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_controller.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_view.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/playback_rate_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

QuizFlowController<String> _controller() {
  final c = QuizFlowController<String>(
    start: () async => QuizFlowSession(
      sessionId: 's1',
      scope: null,
      conflictingScope: null,
      level: '初級',
      questions: const [
        QuizFlowQuestion(
          id: 'q1',
          prompt: 'prompt 1',
          audioUrl: 'https://example.com/1.wav',
          options: [
            QuizFlowOption(id: 1, text: 'opt-a'),
            QuizFlowOption(id: 2, text: 'opt-b'),
          ],
        ),
      ],
    ),
    saveAnswer: (_, _, _) async {},
    submit: (_, _) async => 'done',
  );
  addTearDown(c.dispose);
  return c;
}

final _rateTextPattern = RegExp(r'^\d\.\dx$');

Finder _rateTexts() => find.byWidgetPredicate(
  (w) => w is Text && _rateTextPattern.hasMatch(w.data ?? ''),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
  });

  for (final (mode, scale) in [
    (DisplayMode.senior, 1.5),
    (DisplayMode.senior, 1.0),
    (DisplayMode.standard, 1.15),
    (DisplayMode.kids, 1.15),
  ]) {
    testWidgets(
      'given ${mode.name} 模式 字級 $scale when 360dp 寬顯示題卡並點語速小按鈕 then 播放列與彈出面板都不溢出',
      (tester) async {
        const size = Size(360, 800);
        usePhoneSurface(tester, size: size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await playbackRateController.setRate(1.0);
        final c = _controller();
        await pumpWithDisplayMode(
          tester,
          QuizFlowView(
            controller: c,
            audio: QuizAudio(),
            unitCaption: 'LEVEL · A1',
            unitTitle: '初級單字',
            cardCaption: (_, _) => '選出正確答案',
            onRetry: () async {},
            onConfirm: () async => c.confirmAndNext(),
          ),
          mode,
        );
        await c.load();
        await tester.pump();

        final kids = mode == DisplayMode.kids;
        expect(tester.takeException(), isNull, reason: '題卡播放列溢出');
        expect(find.text(kids ? '聽發音' : '播放發音'), findsOneWidget);
        expect(_rateTexts(), findsOneWidget, reason: '題卡上應有語速小按鈕「N.Nx」');
        expect(find.text('慢'), findsNothing, reason: '題卡上不常駐轉盤');
        expect(find.text(kids ? '說話快慢' : '語速'), findsNothing);
        expect(
          tester.getRect(_rateTexts()).right,
          lessThanOrEqualTo(size.width),
          reason: '小按鈕在畫面寬度內',
        );

        await tester.tap(_rateTexts());
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(find.text(kids ? '說話快慢' : '語速'), findsOneWidget);
        expect(find.text('慢'), findsOneWidget);
        expect(find.text('快'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '彈出面板溢出');
        for (final text in [kids ? '說話快慢' : '語速', '慢', '快']) {
          final r = tester.getRect(find.text(text));
          expect(r.left, greaterThanOrEqualTo(0), reason: '「$text」超出畫面左側');
          expect(
            r.right,
            lessThanOrEqualTo(size.width),
            reason: '「$text」超出畫面右側',
          );
          expect(
            r.bottom,
            lessThanOrEqualTo(size.height),
            reason: '「$text」超出畫面下方',
          );
        }
      },
    );
  }
}
