// 題卡播放列（播放鍵＋語速滾輪）在窄螢幕與放大系統字級下不溢出。
// 預設字級的 360dp 已由 quiz_playback_rate_test 涵蓋，這裡補放大字級：
// 精簡模式的字級上限是 1.5，一般與兒童模式是 1.15（見 AppTypography.clampTextScaler）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_controller.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_view.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

QuizFlowController<String> _controller() {
  final c = QuizFlowController<String>(
    start: () async => QuizFlowSession(
      sessionId: 's1',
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
      'given ${mode.name} 模式 字級 $scale when 360dp 寬顯示題卡 then 播放列不溢出且播放鍵與滾輪都在',
      (tester) async {
        usePhoneSurface(tester, size: const Size(360, 800));
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = _controller();
        await pumpWithDisplayMode(
          tester,
          QuizFlowView(
            controller: c,
            audio: QuizAudio(),
            unitCaption: 'LEVEL · A1',
            unitTitle: '初級單字',
            cardCaption: '選出正確答案',
            onRetry: () async {},
            onConfirm: () async => c.confirmAndNext(),
          ),
          mode,
        );
        await c.load();
        await tester.pump();

        expect(tester.takeException(), isNull, reason: '播放列溢出');
        final kids = mode == DisplayMode.kids;
        expect(find.text(kids ? '聽發音' : '播放發音'), findsOneWidget);
        expect(find.text(kids ? '說話快慢' : '語速'), findsOneWidget);
      },
    );
  }
}
