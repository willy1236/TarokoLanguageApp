// T-05 驗收測試：作答畫面的發音語速。
// 版面：題卡播放區只有一列，左邊播放鍵、右邊語速小按鈕（顯示目前值「1.0x」）；
// 題卡上不常駐轉盤。點小按鈕從畫面下方彈出 modal bottom sheet，面板裡是橫向刻度轉盤：
// 上方一行左側標籤、右側目前值「1.0x」，中間 11 個刻度（0.5～1.5，每格 0.1），
// 金色指針固定在中間，刻度下方左「慢」右「快」。
// 滑動方向：往左滑＝刻度往左移＝右側較大的刻度來到指針下＝語速變大（加快）；
// 往右滑＝語速變小（放慢）；放開時吸附到最近刻度；點刻度可直接選該值（點指針右側選較大值、左側選較小值）。
// 面板用點面板外、往下拉或返回鍵收起；收起後語速維持，按播放以該語速播放。
// 只透過畫面行為驗證：文字、Semantics（label、value、increasedValue、decreasedValue 與
// increase／decrease 動作）、以替身 QuizAudio 觀察按播放時傳入的 rate。
// 語速小按鈕以文字「N.Nx」或 Semantics label 尋找，不依賴私有類別或 Key。
// 語速是全域狀態，每個測試開頭先用 playbackRateController 調回 1.0。
// 文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md「測驗共用流程」段。

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_controller.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_view.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/playback_rate_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

/// 替身：記下每次播放的網址與速度，不碰 audioplayers。
/// 只實作 `QuizAudio` 對外的 `play` 與 `dispose`（任務卡規定 `QuizAudio.play` 介面不變）。
class _FakeAudio implements QuizAudio {
  final plays = <({String? url, double rate})>[];

  @override
  Future<void> play(
    String? url, {
    double rate = 1.0,
    required VoidCallback onError,
  }) async {
    plays.add((url: url, rate: rate));
  }

  @override
  void dispose() {}
}

/// 各模式的兒童版／原文。
({String label, String playLabel, String semanticsPrefix}) _copy(
  DisplayMode m,
) => m == DisplayMode.kids
    ? (label: '說話快慢', playLabel: '聽發音', semanticsPrefix: '調整說話快慢')
    : (label: '語速', playLabel: '播放發音', semanticsPrefix: '調整語速');

const _modes = [DisplayMode.standard, DisplayMode.senior, DisplayMode.kids];

const _phoneSize = Size(414, 1200);

QuizFlowController<String> _controller({int questions = 2}) {
  final c = QuizFlowController<String>(
    start: () async => QuizFlowSession(
      sessionId: 's1',
      scope: null,
      conflictingScope: null,
      level: '初級',
      questions: [
        for (var i = 1; i <= questions; i++)
          QuizFlowQuestion(
            id: 'q$i',
            prompt: 'prompt $i',
            audioUrl: 'https://example.com/$i.wav',
            options: const [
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

Widget _view(QuizFlowController<String> c, QuizAudio audio) => QuizFlowView(
  controller: c,
  audio: audio,
  unitCaption: 'LEVEL · A1',
  unitTitle: '初級單字',
  cardCaption: (_, _) => '選出正確答案',
  onRetry: () async {},
  onConfirm: () async => c.confirmAndNext(),
);

final _wheelLabel = RegExp(r'調整(語速|說話快慢)');
final _rateValue = RegExp(r'^目前 (\d\.\d) 倍$');
final _rateTextPattern = RegExp(r'^\d\.\dx$');

/// 畫面上所有形如「1.0x」的 Text：題卡上的小按鈕一個，彈出面板開著時再加轉盤指針上方那一個。
Finder _rateTexts() => find.byWidgetPredicate(
  (w) => w is Text && _rateTextPattern.hasMatch(w.data ?? ''),
);

/// 面板收起時，題卡上語速小按鈕顯示的「N.Nx」；找不到或不只一個就讓測試失敗。
Finder _buttonText() {
  expect(_rateTexts(), findsOneWidget, reason: '面板收起時，畫面上應只有語速小按鈕上的一個「N.Nx」');
  return _rateTexts();
}

/// 找出彈出面板裡語速轉盤的語意節點：label 是「調整…」、value 是「目前 N 倍」、帶 increase 或 decrease 動作。
/// 找不到回 null。
Finder? _wheel(WidgetTester tester) {
  final candidates = find.bySemanticsLabel(_wheelLabel);
  for (var i = 0; i < candidates.evaluate().length; i++) {
    final data = tester.getSemantics(candidates.at(i)).getSemanticsData();
    if (_rateValue.hasMatch(data.value) &&
        (data.hasAction(SemanticsAction.increase) ||
            data.hasAction(SemanticsAction.decrease))) {
      return candidates.at(i);
    }
  }
  return null;
}

/// 目前轉盤的 Semantics 所報的語速。畫面上沒有轉盤時回 null。
double? _semanticRate(WidgetTester tester) {
  final wheel = _wheel(tester);
  if (wheel == null) return null;
  final value = tester.getSemantics(wheel).getSemanticsData().value;
  return double.parse(_rateValue.firstMatch(value)!.group(1)!);
}

Future<void> _pumpWheel(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _step(
  WidgetTester tester,
  SemanticsAction action, [
  int times = 1,
]) async {
  for (var i = 0; i < times; i++) {
    expect(_wheel(tester), isNotNull, reason: '畫面上找不到語速轉盤（彈出面板沒開？）');
    // 到邊界時實作可以拿掉該方向的動作，此時什麼都不做。
    final target = find.semantics.byAction(action);
    if (target.evaluate().isEmpty) return;
    tester.semantics.performAction(target, action);
    await _pumpWheel(tester);
  }
}

/// 題卡播放區（面板收起）。全域語速先調回 1.0。
Future<_FakeAudio> _pump(
  WidgetTester tester,
  DisplayMode mode, {
  int questions = 2,
  Size size = _phoneSize,
}) async {
  usePhoneSurface(tester, size: size);
  await playbackRateController.setRate(1.0);
  final audio = _FakeAudio();
  final c = _controller(questions: questions);
  await pumpWithDisplayMode(tester, _view(c, audio), mode);
  await c.load();
  await tester.pump();
  return audio;
}

/// 點題卡上的語速小按鈕，等彈出面板出現。
Future<void> _openSheet(WidgetTester tester, DisplayMode mode) async {
  await tester.tap(_buttonText());
  await _pumpWheel(tester);
  expect(
    find.text(_copy(mode).label),
    findsOneWidget,
    reason: '點語速小按鈕後應彈出轉盤面板',
  );
}

/// 題卡播放區加上已彈出的面板。
Future<_FakeAudio> _pumpOpen(
  WidgetTester tester,
  DisplayMode mode, {
  int questions = 2,
  Size size = _phoneSize,
}) async {
  final audio = await _pump(tester, mode, questions: questions, size: size);
  await _openSheet(tester, mode);
  return audio;
}

/// 點面板外（畫面左上角是遮罩）收起面板。
Future<void> _closeByTapOutside(WidgetTester tester, DisplayMode mode) async {
  await tester.tapAt(const Offset(8, 8));
  await _pumpWheel(tester);
  expect(find.text(_copy(mode).label), findsNothing, reason: '點面板外後面板應收起');
}

/// 開啟語意樹，測試本體結束前一定要 dispose。
Future<void> _withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

Future<void> _tapPlay(WidgetTester tester, DisplayMode mode) async {
  final label = _copy(mode).playLabel;
  expect(find.text(label), findsOneWidget, reason: '找不到播放鍵「$label」');
  await tester.tap(find.text(label));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
  });

  for (final mode in _modes) {
    group('${mode.name} 模式：彈出面板與轉盤', () {
      testWidgets(
        'given 在面板 decrease 三次 when 收起後按播放 then 小按鈕是「0.7x」，以 0.7 倍播放',
        (tester) async {
          await _withSemantics(tester, () async {
            final audio = await _pumpOpen(tester, mode);

            await _step(tester, SemanticsAction.decrease, 3);
            expect(_semanticRate(tester), closeTo(0.7, 1e-9));
            await _closeByTapOutside(tester, mode);

            expect(find.text('0.7x'), findsOneWidget);
            await _tapPlay(tester, mode);
            expect(audio.plays.single.rate, closeTo(0.7, 1e-9));
          });
        },
      );
    });
  }
}
