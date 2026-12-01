// T-05 驗收測試：作答畫面題卡上的語速刻度轉盤（使用者實機檢視後由垂直轉盤改成橫向刻度轉盤）。
// 版面：播放鍵獨佔一列；其下一整列寬的轉盤，上方一行左側標籤、右側目前值「1.0x」，
// 中間是 11 個刻度（0.5～1.5，每格 0.1），金色指針固定在中間，刻度下方左「慢」右「快」。
// 滑動方向：往左滑＝刻度往左移＝右側較大的刻度來到指針下＝語速變大（加快）；
// 往右滑＝語速變小（放慢）；放開時吸附到最近刻度；點刻度可直接選該值（點指針右側選較大值、左側選較小值）。
// 只透過畫面行為驗證：文字、Semantics（label、value、increasedValue、decreasedValue 與
// increase／decrease 動作）、
// 以替身 QuizAudio 觀察按播放時傳入的 rate。不引用尚未存在的類別、檔案或 key；
// 語速是全域狀態，每個測試開頭先用轉盤把它調回 1.0。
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

/// 畫面上形如「1.0x」的語速數字，轉盤只該顯示指針上方那一個。
int _rateTextCount(WidgetTester tester) => find
    .byWidgetPredicate(
      (w) => w is Text && RegExp(r'^\d\.\dx$').hasMatch(w.data ?? ''),
    )
    .evaluate()
    .length;

/// 刻度列的中心：x 取「慢」「快」小字的中點（也就是指針所在），
/// y 取標籤列與「慢」「快」小字之間（刻度列在這兩者之間）。
Offset _dialCenter(WidgetTester tester, DisplayMode mode) {
  for (final text in [_copy(mode).label, '慢', '快']) {
    expect(find.text(text), findsOneWidget, reason: '畫面上找不到轉盤的「$text」');
  }
  final label = tester.getCenter(find.text(_copy(mode).label));
  final slow = tester.getCenter(find.text('慢'));
  final fast = tester.getCenter(find.text('快'));
  return Offset((slow.dx + fast.dx) / 2, (label.dy + slow.dy) / 2);
}

final _rateValue = RegExp(r'^目前 (\d\.\d) 倍$');

/// 找出語速轉盤的語意節點：label 是「調整…」、value 是「目前 N 倍」、帶 increase 或 decrease 動作。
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
  expect(wheel, isNotNull, reason: '畫面上找不到語速轉盤');
  return tester.getSemantics(wheel!).getSemanticsData();
}

/// 目前轉盤的 Semantics 所報的語速。畫面上沒有轉盤時回 null。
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
    expect(_wheel(tester), isNotNull, reason: '畫面上找不到語速轉盤');
    // 到邊界時實作可以拿掉該方向的動作，此時什麼都不做。
    final target = find.semantics.byAction(action);
    if (target.evaluate().isEmpty) return;
    tester.semantics.performAction(target, action);
    await _pumpWheel(tester);
  }
}

/// 全域語速會跨測試保留，開頭先調回 1.0；沒有轉盤時什麼都不做。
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

      testWidgets('given 作答中 when 顯示題卡 then 轉盤標籤是「${copy.label}」', (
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
        'given 預設 when 顯示 then 轉盤顯示「1.0x」，Semantics label 是「${copy.semanticsPrefix}」、value 是「目前 1.0 倍」',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            expect(find.text('1.0x'), findsOneWidget);
            expect(_rateTextCount(tester), 1, reason: '只顯示指針上方那一個語速數字，不顯示相鄰值');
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

      testWidgets('given 轉盤 when 讀 Semantics then 同時提供 increase 與 decrease', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          final wheel = _wheel(tester);
          expect(wheel, isNotNull, reason: '畫面上找不到可 increase 的語速轉盤');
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

      testWidgets('given 轉盤 increase 兩次 when 按播放 then 以 1.2 倍播放', (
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

      testWidgets('given 轉盤 decrease 三次 when 按播放 then 以 0.7 倍播放', (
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
            expect(find.text('0.9x'), findsOneWidget);
            expect(_rateTextCount(tester), 1, reason: '只顯示指針上方那一個語速數字，不顯示相鄰值');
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

      testWidgets('given 調成 0.7 when 換到下一題 then 轉盤仍是 0.7，按播放用 0.7', (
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

      testWidgets('given 調成 1.3 when 離開作答畫面再重新進入 then 轉盤仍是 1.3', (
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

  group('橫向轉盤', () {
    for (final mode in _modes) {
      group('${mode.name} 模式', () {
        testWidgets('given 預設 1.0 when 往左大幅滑動 then 加快到上限 1.5，按播放用 1.5', (
          tester,
        ) async {
          await _withSemantics(tester, () async {
            final audio = await _pump(tester, mode);

            await tester.dragFrom(
              _dialCenter(tester, mode),
              const Offset(-600, 0),
            );
            await _pumpWheel(tester);

            expect(_semanticRate(tester), closeTo(1.5, 1e-9));
            expect(find.text('1.5x'), findsOneWidget);
            await _tapPlay(tester, mode);
            expect(audio.plays.single.rate, closeTo(1.5, 1e-9));
          });
        });

        testWidgets('given 預設 1.0 when 往右大幅滑動 then 放慢到下限 0.5，按播放用 0.5', (
          tester,
        ) async {
          await _withSemantics(tester, () async {
            final audio = await _pump(tester, mode);

            await tester.dragFrom(
              _dialCenter(tester, mode),
              const Offset(600, 0),
            );
            await _pumpWheel(tester);

            expect(_semanticRate(tester), closeTo(0.5, 1e-9));
            expect(find.text('0.5x'), findsOneWidget);
            await _tapPlay(tester, mode);
            expect(audio.plays.single.rate, closeTo(0.5, 1e-9));
          });
        });

        testWidgets(
          'given 預設 1.0 when 往左小幅滑動後放開 then 吸附在 0.1 的格點、比 1.0 大、且顯示與 Semantics 一致',
          (tester) async {
            await _withSemantics(tester, () async {
              await _pump(tester, mode);

              await tester.dragFrom(
                _dialCenter(tester, mode),
                const Offset(-45, 0),
              );
              await _pumpWheel(tester);

              final rate = _semanticRate(tester)!;
              expect(rate, greaterThan(1.0), reason: '往左滑應該加快');
              expect(rate, lessThanOrEqualTo(1.5));
              expect(
                (rate * 10 - (rate * 10).roundToDouble()).abs(),
                lessThan(1e-6),
                reason: '放開後應吸附在 0.1 的格點',
              );
              expect(find.text('${rate.toStringAsFixed(1)}x'), findsOneWidget);
              expect(_rateTextCount(tester), 1);
            });
          },
        );

        testWidgets('given 預設 1.0 when 往右小幅滑動後放開 then 吸附在格點且比 1.0 小', (
          tester,
        ) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            await tester.dragFrom(
              _dialCenter(tester, mode),
              const Offset(45, 0),
            );
            await _pumpWheel(tester);

            final rate = _semanticRate(tester)!;
            expect(rate, lessThan(1.0), reason: '往右滑應該放慢');
            expect(rate, greaterThanOrEqualTo(0.5));
            expect(
              (rate * 10 - (rate * 10).roundToDouble()).abs(),
              lessThan(1e-6),
            );
          });
        });

        testWidgets('given 往左滑到底 when 往右大幅滑回 then 回到下限，來回都停在範圍內', (
          tester,
        ) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);
            final center = _dialCenter(tester, mode);

            await tester.dragFrom(center, const Offset(-600, 0));
            await _pumpWheel(tester);
            expect(_semanticRate(tester), closeTo(1.5, 1e-9));
            await tester.dragFrom(center, const Offset(600, 0));
            await _pumpWheel(tester);

            expect(_semanticRate(tester), closeTo(0.5, 1e-9));
          });
        });

        testWidgets('given 預設 1.0 when 點指針右側的刻度 then 直接選到較大的值', (tester) async {
          await _withSemantics(tester, () async {
            final audio = await _pump(tester, mode);

            await tester.tapAt(_dialCenter(tester, mode) + const Offset(60, 0));
            await _pumpWheel(tester);

            final rate = _semanticRate(tester)!;
            expect(rate, greaterThan(1.0));
            expect(rate, lessThanOrEqualTo(1.5));
            expect(
              (rate * 10 - (rate * 10).roundToDouble()).abs(),
              lessThan(1e-6),
              reason: '點刻度應該選到格點上的值',
            );
            await _tapPlay(tester, mode);
            expect(audio.plays.single.rate, closeTo(rate, 1e-9));
          });
        });

        testWidgets('given 預設 1.0 when 點指針左側的刻度 then 直接選到較小的值', (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            await tester.tapAt(_dialCenter(tester, mode) - const Offset(60, 0));
            await _pumpWheel(tester);

            final rate = _semanticRate(tester)!;
            expect(rate, lessThan(1.0));
            expect(rate, greaterThanOrEqualTo(0.5));
          });
        });

        testWidgets('given 點越遠的刻度 when 比較 then 離指針越遠選到的值越極端', (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);
            final center = _dialCenter(tester, mode);

            await tester.tapAt(center + const Offset(40, 0));
            await _pumpWheel(tester);
            final near = _semanticRate(tester)!;
            await _resetRate(tester);
            await tester.tapAt(center + const Offset(120, 0));
            await _pumpWheel(tester);
            final far = _semanticRate(tester)!;

            expect(near, greaterThan(1.0));
            expect(far, greaterThanOrEqualTo(near));
          });
        });

        testWidgets('given 作答中 when 看版面 then 播放鍵獨佔一列、其下是轉盤，且只有一個語速數字', (
          tester,
        ) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);
            final copy = _copy(mode);
            for (final text in [copy.playLabel, copy.label, '1.0x', '慢', '快']) {
              expect(find.text(text), findsOneWidget, reason: '畫面上找不到「$text」');
            }

            final play = tester.getRect(find.text(copy.playLabel));
            final label = tester.getRect(find.text(copy.label));
            final value = tester.getRect(find.text('1.0x'));
            final slow = tester.getRect(find.text('慢'));
            final fast = tester.getRect(find.text('快'));

            expect(
              label.top,
              greaterThan(play.bottom),
              reason: '轉盤的標籤列在播放鍵下方，兩者不同一列',
            );
            expect(value.top, greaterThan(play.bottom));
            expect(
              (value.center.dy - label.center.dy).abs(),
              lessThan(label.height),
              reason: '標籤與目前值同一行',
            );
            expect(value.left, greaterThan(label.right), reason: '標籤在左、目前值在右');
            expect(slow.top, greaterThan(label.bottom), reason: '「慢」「快」在刻度下方');
            expect(fast.top, greaterThan(label.bottom));
            expect(slow.center.dx, lessThan(fast.center.dx), reason: '左慢右快');
            expect(_rateTextCount(tester), 1);
          });
        });

        testWidgets('given 作答中 when 看刻度下方 then 有「慢」「快」小字，各一個', (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            expect(find.text('慢'), findsOneWidget);
            expect(find.text('快'), findsOneWidget);
          });
        });
      });
    }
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
    testWidgets('given 精簡模式 when 量轉盤 then 觸控高度至少 48', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.senior);
        final wheel = _wheel(tester);
        expect(wheel, isNotNull, reason: '畫面上找不到語速轉盤');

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
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'given ${mode.name} 模式、系統字級 $scale when 360dp 寬顯示作答畫面並改值 then 不溢出',
          (tester) async {
            await _withSemantics(tester, () async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              await _pump(tester, mode, size: const Size(360, 640));
              expect(
                find.text(_copy(mode).label),
                findsOneWidget,
                reason: '確認轉盤標籤在畫面上',
              );
              expect(find.text('慢'), findsOneWidget);
              expect(find.text('快'), findsOneWidget);
              expect(tester.takeException(), isNull);

              await _step(tester, SemanticsAction.increase, 5);
              expect(tester.takeException(), isNull);
              await _step(tester, SemanticsAction.decrease, 10);
              expect(tester.takeException(), isNull);
              await tester.dragFrom(
                _dialCenter(tester, mode),
                const Offset(-300, 0),
              );
              await _pumpWheel(tester);
              expect(tester.takeException(), isNull);
            });
          },
        );
      }
    }
  });
}
