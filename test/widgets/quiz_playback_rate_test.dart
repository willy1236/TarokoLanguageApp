// T-05 驗收測試：作答畫面題卡上的語速滾輪。
// 只透過畫面行為驗證：文字、Semantics（label、value、increasedValue、decreasedValue 與
// increase／decrease 動作）、
// 以替身 QuizAudio 觀察按播放時傳入的 rate。不引用尚未存在的類別、檔案或 key；
// 語速是全域狀態，每個測試開頭先用滾輪把它調回 1.0。
// 文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md「測驗共用流程」段。
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_controller.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_view.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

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

QuizFlowController<String> _controller({int questions = 2}) {
  final c = QuizFlowController<String>(
    start: () async => QuizFlowSession(
      sessionId: 's1',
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
  cardCaption: '選出正確答案',
  onRetry: () async {},
  onConfirm: () async => c.confirmAndNext(),
);

final _wheelLabel = RegExp(r'調整(語速|說話快慢)');
final _rateValue = RegExp(r'^目前 (\d\.\d) 倍$');

/// 找出語速滾輪的語意節點：label 是「調整…」、value 是「目前 N 倍」、帶 increase 或 decrease 動作。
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

SemanticsData _wheelData(WidgetTester tester) {
  final wheel = _wheel(tester);
  expect(wheel, isNotNull, reason: '畫面上找不到語速滾輪');
  return tester.getSemantics(wheel!).getSemanticsData();
}

/// 目前滾輪的 Semantics 所報的語速。畫面上沒有滾輪時回 null。
double? _semanticRate(WidgetTester tester) {
  final wheel = _wheel(tester);
  if (wheel == null) return null;
  final value = tester.getSemantics(wheel).getSemanticsData().value;
  return double.parse(_rateValue.firstMatch(value)!.group(1)!);
}

/// 一格的讀屏文字，例如 0.9 → 「目前 0.9 倍」。
String _said(double rate) => '目前 ${rate.toStringAsFixed(1)} 倍';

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
    expect(_wheel(tester), isNotNull, reason: '畫面上找不到語速滾輪');
    // 到邊界時實作可以拿掉該方向的動作，此時什麼都不做。
    final target = find.semantics.byAction(action);
    if (target.evaluate().isEmpty) return;
    tester.semantics.performAction(target, action);
    await _pumpWheel(tester);
  }
}

/// 全域語速會跨測試保留，開頭先調回 1.0；沒有滾輪時什麼都不做。
Future<void> _resetRate(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    final rate = _semanticRate(tester);
    if (rate == null || (rate - 1.0).abs() < 0.05) return;
    await _step(
      tester,
      rate > 1.0 ? SemanticsAction.decrease : SemanticsAction.increase,
    );
  }
}

Future<_FakeAudio> _pump(
  WidgetTester tester,
  DisplayMode mode, {
  int questions = 2,
  Size size = const Size(414, 1200),
}) async {
  usePhoneSurface(tester, size: size);
  final audio = _FakeAudio();
  final c = _controller(questions: questions);
  await pumpWithDisplayMode(tester, _view(c, audio), mode);
  await c.load();
  await tester.pump();
  await _resetRate(tester);
  return audio;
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
    final copy = _copy(mode);
    group('${mode.name} 模式', () {
      testWidgets('given 作答中 when 顯示題卡 then 播放鍵「${copy.playLabel}」只有一顆', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          expect(find.text(copy.playLabel), findsOneWidget);
        });
      });

      testWidgets('given 作答中 when 顯示題卡 then 沒有「慢速」鈕（文字與 Semantics 都沒有）', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          for (final removed in ['慢速', '慢慢聽']) {
            expect(find.text(removed), findsNothing, reason: '不該出現「$removed」');
          }
          expect(find.bySemanticsLabel(RegExp('慢速播放發音')), findsNothing);
          expect(find.bySemanticsLabel(RegExp('慢慢聽')), findsNothing);
        });
      });

      testWidgets('given 作答中 when 顯示題卡 then 滾輪標籤是「${copy.label}」', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          expect(find.text(copy.label), findsOneWidget);
          final other = mode == DisplayMode.kids ? '語速' : '說話快慢';
          expect(find.text(other), findsNothing);
        });
      });

      testWidgets(
        'given 預設 when 顯示 then 滾輪顯示「1.0x」，Semantics label 是「${copy.semanticsPrefix}」、value 是「目前 1.0 倍」',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            expect(find.text('1.0x'), findsWidgets);
            for (final bad in ['1x', '1.00x', '1.0X', '1.0 x']) {
              expect(find.text(bad), findsNothing, reason: '格式不該是「$bad」');
            }
            final data = _wheelData(tester);
            expect(data.label, contains(copy.semanticsPrefix));
            expect(
              data.label,
              isNot(contains('目前')),
              reason: '「目前 N 倍」要放在 value，不在 label',
            );
            expect(data.value, _said(1.0));
            expect(data.increasedValue, _said(1.1));
            expect(data.decreasedValue, _said(0.9));
          });
        },
      );

      testWidgets('given 滾輪 when 讀 Semantics then 同時提供 increase 與 decrease', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          final wheel = _wheel(tester);
          expect(wheel, isNotNull, reason: '畫面上找不到可 increase 的語速滾輪');
          final data = tester.getSemantics(wheel!).getSemanticsData();
          expect(data.hasAction(SemanticsAction.increase), isTrue);
          expect(data.hasAction(SemanticsAction.decrease), isTrue);
        });
      });

      testWidgets('given 預設 1.0 when 按播放 then 以 1.0 倍播放當題音檔', (tester) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);

          await _tapPlay(tester, mode);

          expect(audio.plays, hasLength(1));
          expect(audio.plays.single.url, 'https://example.com/1.wav');
          expect(audio.plays.single.rate, closeTo(1.0, 1e-9));
        });
      });

      testWidgets('given 滾輪 increase 兩次 when 按播放 then 以 1.2 倍播放', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);

          await _step(tester, SemanticsAction.increase, 2);
          expect(_semanticRate(tester), closeTo(1.2, 1e-9));
          await _tapPlay(tester, mode);

          expect(audio.plays.single.rate, closeTo(1.2, 1e-9));
        });
      });

      testWidgets('given 滾輪 decrease 三次 when 按播放 then 以 0.7 倍播放', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);

          await _step(tester, SemanticsAction.decrease, 3);
          expect(_semanticRate(tester), closeTo(0.7, 1e-9));
          await _tapPlay(tester, mode);

          expect(audio.plays.single.rate, closeTo(0.7, 1e-9));
        });
      });

      testWidgets(
        'given 改值後 when 看標籤 then value 同步為「目前 0.9 倍」、increasedValue 為 1.0、decreasedValue 為 0.8，且顯示「0.9x」',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            await _step(tester, SemanticsAction.decrease);

            final data = _wheelData(tester);
            expect(data.label, contains(copy.semanticsPrefix));
            expect(data.value, _said(0.9));
            expect(data.increasedValue, _said(1.0));
            expect(data.decreasedValue, _said(0.8));
            expect(find.text('0.9x'), findsWidgets);
          });
        },
      );

      testWidgets('given 已到上限 1.5 when 再 increase then 維持 1.5', (tester) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          await _step(tester, SemanticsAction.increase, 5);
          expect(_semanticRate(tester), closeTo(1.5, 1e-9));
          final atMax = _wheelData(tester);
          expect(atMax.value, _said(1.5));
          expect(atMax.increasedValue, isEmpty, reason: '上限沒有更大的值可念');
          expect(atMax.decreasedValue, _said(1.4));
          await _step(tester, SemanticsAction.increase, 2);

          expect(_semanticRate(tester), closeTo(1.5, 1e-9));
        });
      });

      testWidgets('given 已到下限 0.5 when 再 decrease then 維持 0.5', (tester) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          await _step(tester, SemanticsAction.decrease, 5);
          expect(_semanticRate(tester), closeTo(0.5, 1e-9));
          final atMin = _wheelData(tester);
          expect(atMin.value, _said(0.5));
          expect(atMin.decreasedValue, isEmpty, reason: '下限沒有更小的值可念');
          expect(atMin.increasedValue, _said(0.6));
          await _step(tester, SemanticsAction.decrease, 2);

          expect(_semanticRate(tester), closeTo(0.5, 1e-9));
        });
      });

      testWidgets('given 調成 0.7 when 換到下一題 then 滾輪仍是 0.7，按播放用 0.7', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);
          await _step(tester, SemanticsAction.decrease, 3);

          await tester.tap(find.text('opt-a'));
          await tester.pump();
          await tester.tap(find.text('下一題 →'));
          await tester.pumpAndSettle();
          expect(find.text('prompt 2'), findsOneWidget, reason: '應已換到第二題');

          expect(_semanticRate(tester), closeTo(0.7, 1e-9));
          await _tapPlay(tester, mode);
          expect(audio.plays.single.url, 'https://example.com/2.wav');
          expect(audio.plays.single.rate, closeTo(0.7, 1e-9));
        });
      });

      testWidgets('given 調成 1.3 when 離開作答畫面再重新進入 then 滾輪仍是 1.3', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);
          await _step(tester, SemanticsAction.increase, 3);
          expect(_semanticRate(tester), closeTo(1.3, 1e-9));

          await tester.pumpWidget(const SizedBox.shrink());
          final c = _controller();
          await pumpWithDisplayMode(tester, _view(c, audio), mode);
          await c.load();
          await tester.pump();

          expect(_semanticRate(tester), closeTo(1.3, 1e-9));
          await _tapPlay(tester, mode);
          expect(audio.plays.last.rate, closeTo(1.3, 1e-9));
        });
      });
    });
  }

  group('滑動滾輪', () {
    testWidgets('given 預設 1.0 when 往上滑 then 選中的語速即時改變且仍在 0.5～1.5', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        final audio = await _pump(tester, DisplayMode.standard);
        final wheel = _wheel(tester);
        expect(wheel, isNotNull, reason: '畫面上找不到語速滾輪');

        await tester.drag(wheel!, const Offset(0, -60));
        await _pumpWheel(tester);

        final rate = _semanticRate(tester)!;
        expect(rate, isNot(closeTo(1.0, 1e-9)), reason: '滑動後語速應該改變');
        expect(rate, inInclusiveRange(0.5, 1.5));
        expect(
          (rate * 10 - (rate * 10).roundToDouble()).abs(),
          lessThan(1e-6),
          reason: '應停在 0.1 的格點上',
        );
        await _tapPlay(tester, DisplayMode.standard);
        expect(audio.plays.single.rate, closeTo(rate, 1e-9));
      });
    });

    testWidgets('given 往上滑改值 when 往下滑同樣距離 then 回到 1.0', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.standard);
        final wheel = _wheel(tester);
        expect(wheel, isNotNull, reason: '畫面上找不到語速滾輪');

        await tester.drag(wheel!, const Offset(0, -60));
        await _pumpWheel(tester);
        await tester.drag(wheel, const Offset(0, 60));
        await _pumpWheel(tester);

        expect(_semanticRate(tester), closeTo(1.0, 1e-9));
      });
    });
  });

  group('模式切換', () {
    testWidgets('given 兒童模式 when 切到一般模式 then 標籤與 Semantics 立即換回原文，語速不變', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.kids);
        await _step(tester, SemanticsAction.increase, 2);
        expect(find.text('說話快慢'), findsOneWidget);

        await displayModeController.setMode(DisplayMode.standard);
        await tester.pump();

        expect(find.text('語速'), findsOneWidget);
        expect(find.text('說話快慢'), findsNothing);
        final data = _wheelData(tester);
        expect(data.label, contains('調整語速'));
        expect(data.label, isNot(contains('說話快慢')));
        expect(data.value, _said(1.2));
        expect(data.increasedValue, _said(1.3));
        expect(data.decreasedValue, _said(1.1));
      });
    });
  });

  group('精簡模式尺寸', () {
    testWidgets('given 精簡模式 when 量滾輪 then 觸控高度至少 48', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.senior);
        final wheel = _wheel(tester);
        expect(wheel, isNotNull, reason: '畫面上找不到語速滾輪');

        expect(tester.getSize(wheel!).height, greaterThanOrEqualTo(48));
      });
    });

    testWidgets('given 精簡模式 when 比標籤字級 then 比一般模式大', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.standard);
        expect(find.text('語速'), findsOneWidget, reason: '一般模式缺少「語速」標籤');
        final standardSize = tester
            .widget<Text>(find.text('語速'))
            .style!
            .fontSize!;

        await _pump(tester, DisplayMode.senior);
        expect(find.text('語速'), findsOneWidget, reason: '精簡模式缺少「語速」標籤');
        final seniorSize = tester
            .widget<Text>(find.text('語速'))
            .style!
            .fontSize!;

        expect(seniorSize, greaterThan(standardSize));
      });
    });
  });

  group('360dp 寬不溢出', () {
    for (final mode in _modes) {
      testWidgets('given ${mode.name} 模式 when 360dp 寬顯示作答畫面並改值 then 不溢出', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode, size: const Size(360, 640));
          expect(
            find.text(_copy(mode).label),
            findsOneWidget,
            reason: '確認滾輪標籤在畫面上',
          );
          expect(tester.takeException(), isNull);

          await _step(tester, SemanticsAction.increase, 5);
          expect(tester.takeException(), isNull);
          await _step(tester, SemanticsAction.decrease, 10);
          expect(tester.takeException(), isNull);
        });
      });
    }
  });
}
