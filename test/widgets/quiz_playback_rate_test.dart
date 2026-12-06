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
import 'dart:math' as math;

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

int _rateTextCount() => _rateTexts().evaluate().length;

/// 畫面上所有「N.Nx」文字的內容（去重），用來確認沒有顯示相鄰值。
Set<String> _rateTextValues() => {
  for (final e in _rateTexts().evaluate()) (e.widget as Text).data!,
};

/// 面板收起時，題卡上語速小按鈕顯示的「N.Nx」；找不到或不只一個就讓測試失敗。
Finder _buttonText() {
  expect(_rateTexts(), findsOneWidget, reason: '面板收起時，畫面上應只有語速小按鈕上的一個「N.Nx」');
  return _rateTexts();
}

double _buttonRate() {
  final text = (_buttonText().evaluate().single.widget as Text).data!;
  return double.parse(text.substring(0, text.length - 1));
}

/// 找語速小按鈕的語意節點：label 是「調整…」、value 是「目前 N 倍」、是按鈕、不是可 increase／decrease 的轉盤。
/// 找不到回 null。
SemanticsData? _buttonData(WidgetTester tester) {
  final candidates = find.bySemanticsLabel(_wheelLabel);
  for (var i = 0; i < candidates.evaluate().length; i++) {
    final data = tester.getSemantics(candidates.at(i)).getSemanticsData();
    if (_rateValue.hasMatch(data.value) &&
        data.flagsCollection.isButton &&
        !data.hasAction(SemanticsAction.increase) &&
        !data.hasAction(SemanticsAction.decrease)) {
      return data;
    }
  }
  return null;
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

SemanticsData _wheelData(WidgetTester tester) {
  final wheel = _wheel(tester);
  expect(wheel, isNotNull, reason: '畫面上找不到語速轉盤（彈出面板沒開？）');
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

/// 刻度列的中心：x 取「慢」「快」小字的中點（也就是指針所在），
/// y 取標籤列與「慢」「快」小字之間（刻度列在這兩者之間）。需彈出面板已開。
Offset _dialCenter(WidgetTester tester, DisplayMode mode) {
  for (final text in [_copy(mode).label, '慢', '快']) {
    expect(find.text(text), findsOneWidget, reason: '畫面上找不到轉盤的「$text」');
  }
  final label = tester.getCenter(find.text(_copy(mode).label));
  final slow = tester.getCenter(find.text('慢'));
  final fast = tester.getCenter(find.text('快'));
  return Offset((slow.dx + fast.dx) / 2, (label.dy + slow.dy) / 2);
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

Future<void> _closeByBack(WidgetTester tester, DisplayMode mode) async {
  await tester.binding.handlePopRoute();
  await _pumpWheel(tester);
  expect(find.text(_copy(mode).label), findsNothing, reason: '按返回鍵後面板應收起');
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
    group('${mode.name} 模式：題卡播放區', () {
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

      testWidgets(
        'given 作答中 when 顯示題卡 then 題卡上沒有常駐轉盤（沒有「慢」「快」小字、沒有轉盤 Semantics）',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            expect(find.text('慢'), findsNothing);
            expect(find.text('快'), findsNothing);
            expect(
              _wheel(tester),
              isNull,
              reason: '題卡上不該有可 increase／decrease 的轉盤',
            );
          });
        },
      );

      testWidgets('given 預設 when 顯示題卡 then 語速小按鈕顯示「1.0x」，且只有這一個語速數字', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          expect(find.text('1.0x'), findsOneWidget);
          expect(_rateTextCount(), 1);
          for (final bad in ['1x', '1.00x', '1.0X', '1.0 x']) {
            expect(find.text(bad), findsNothing, reason: '格式不該是「$bad」');
          }
        });
      });

      testWidgets(
        'given 預設 when 讀小按鈕 Semantics then 是按鈕、label 是「${copy.semanticsPrefix}」、value 是「目前 1.0 倍」',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);

            final data = _buttonData(tester);
            expect(
              data,
              isNotNull,
              reason: '找不到語速小按鈕的 Semantics（按鈕、label「調整…」、value「目前 N 倍」）',
            );
            expect(data!.label, contains(copy.semanticsPrefix));
            expect(
              data.label,
              isNot(contains('目前')),
              reason: '「目前 N 倍」要放在 value，不在 label',
            );
            expect(data.value, _said(1.0));
            expect(data.flagsCollection.isButton, isTrue);
          });
        },
      );

      testWidgets('given 作答中 when 看版面 then 播放鍵與語速小按鈕同一列，小按鈕在右', (tester) async {
        await _withSemantics(tester, () async {
          await _pump(tester, mode);

          final play = tester.getRect(find.text(copy.playLabel));
          final rate = tester.getRect(_buttonText());

          expect(
            (play.center.dy - rate.center.dy).abs(),
            lessThan(math.max(play.height, rate.height)),
            reason: '播放鍵與語速小按鈕垂直中心要大致對齊（同一列）',
          );
          expect(rate.left, greaterThan(play.right), reason: '小按鈕在播放鍵右邊');
        });
      });

      testWidgets(
        'given 360dp 寬 640dp 高的手機 when 顯示題卡 then 第一屏就看得到全部選項（播放區沒有常駐轉盤佔高）',
        (tester) async {
          await _withSemantics(tester, () async {
            const size = Size(360, 640);
            await _pump(tester, mode, size: size);

            for (final option in ['opt-a', 'opt-b']) {
              expect(
                tester.getRect(find.text(option)).bottom,
                lessThanOrEqualTo(size.height),
                reason: '選項「$option」應在不捲動的第一屏內',
              );
            }
          });
        },
      );

      testWidgets('given 預設 1.0 when 按播放 then 以 1.0 倍播放當題音檔', (tester) async {
        await _withSemantics(tester, () async {
          final audio = await _pump(tester, mode);

          await _tapPlay(tester, mode);

          expect(audio.plays, hasLength(1));
          expect(audio.plays.single.url, 'https://example.com/1.wav');
          expect(audio.plays.single.rate, closeTo(1.0, 1e-9));
        });
      });
    });

    group('${mode.name} 模式：彈出面板與轉盤', () {
      testWidgets(
        'given 題卡 when 點語速小按鈕 then 從下方彈出面板，內有標籤「${copy.label}」、「1.0x」、「慢」「快」與可調整的轉盤',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pump(tester, mode);
            expect(find.text(copy.label), findsNothing, reason: '點之前面板不該存在');

            await _openSheet(tester, mode);

            for (final text in [copy.label, '慢', '快']) {
              expect(find.text(text), findsOneWidget, reason: '面板上找不到「$text」');
            }
            final other = mode == DisplayMode.kids ? '語速' : '說話快慢';
            expect(find.text(other), findsNothing);
            final wheel = _wheel(tester);
            expect(wheel, isNotNull, reason: '面板裡應有語速轉盤');
            final data = tester.getSemantics(wheel!).getSemanticsData();
            expect(data.hasAction(SemanticsAction.increase), isTrue);
            expect(data.hasAction(SemanticsAction.decrease), isTrue);
            final label = tester.getRect(find.text(copy.label));
            expect(
              label.center.dy,
              greaterThan(_phoneSize.height / 2),
              reason: '面板從畫面下方彈出，轉盤標籤在畫面下半部',
            );
          });
        },
      );

      testWidgets(
        'given 面板開著 when 看版面 then 標籤在左、目前值在右同一行，「慢」「快」在刻度下方左慢右快，且只有一個語速數字',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pumpOpen(tester, mode);

            final label = tester.getRect(find.text(copy.label));
            final slow = tester.getRect(find.text('慢'));
            final fast = tester.getRect(find.text('快'));
            // 面板開著時有兩個「1.0x」：題卡上的小按鈕與轉盤上方的目前值；其中與標籤同一行的是轉盤的。
            expect(find.text('1.0x'), findsNWidgets(2));
            final dialValues = _rateTexts().evaluate().where((e) {
              final r = tester.getRect(find.byWidget(e.widget));
              return (r.center.dy - label.center.dy).abs() < label.height;
            });
            expect(dialValues, hasLength(1), reason: '標籤與目前值同一行');
            final value = tester.getRect(
              find.byWidget(dialValues.single.widget),
            );

            expect(value.left, greaterThan(label.right), reason: '標籤在左、目前值在右');
            expect(slow.top, greaterThan(label.bottom), reason: '「慢」「快」在刻度下方');
            expect(fast.top, greaterThan(label.bottom));
            expect(slow.center.dx, lessThan(fast.center.dx), reason: '左慢右快');
            expect(_rateTextValues(), {
              '1.0x',
            }, reason: '整個轉盤只顯示目前語速一個數字，不顯示相鄰值');
          });
        },
      );

      testWidgets(
        'given 面板開著 when 逐格 increase／decrease then 共 11 個刻度 0.5～1.5，每格 0.1',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pumpOpen(tester, mode);

            await _step(tester, SemanticsAction.decrease, 5);
            final seen = <double>[_semanticRate(tester)!];
            for (var i = 0; i < 12; i++) {
              await _step(tester, SemanticsAction.increase);
              final rate = _semanticRate(tester)!;
              if (rate == seen.last) break;
              seen.add(rate);
            }

            expect(seen, hasLength(11));
            for (var i = 0; i < seen.length; i++) {
              expect(seen[i], closeTo(0.5 + i * 0.1, 1e-9));
            }
          });
        },
      );

      testWidgets(
        'given 預設 when 在面板讀轉盤 Semantics then label 是「${copy.semanticsPrefix}」、value 是「目前 1.0 倍」、increasedValue 是 1.1、decreasedValue 是 0.9',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pumpOpen(tester, mode);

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

      testWidgets(
        'given 在面板 increase 兩次 when 看數字 then 轉盤與小按鈕都是「1.2x」，收起後按播放以 1.2 倍播放',
        (tester) async {
          await _withSemantics(tester, () async {
            final audio = await _pumpOpen(tester, mode);

            await _step(tester, SemanticsAction.increase, 2);

            expect(_semanticRate(tester), closeTo(1.2, 1e-9));
            expect(find.text('1.2x'), findsNWidgets(2), reason: '小按鈕與轉盤的數字同步');
            expect(_rateTextValues(), {'1.2x'});
            await _closeByTapOutside(tester, mode);
            expect(find.text('1.2x'), findsOneWidget, reason: '收起後小按鈕維持 1.2x');
            await _tapPlay(tester, mode);
            expect(audio.plays.single.rate, closeTo(1.2, 1e-9));
          });
        },
      );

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

      testWidgets(
        'given 改值後 when 看標籤 then value 同步為「目前 0.9 倍」、increasedValue 為 1.0、decreasedValue 為 0.8，且顯示「0.9x」',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pumpOpen(tester, mode);

            await _step(tester, SemanticsAction.decrease);

            final data = _wheelData(tester);
            expect(data.label, contains(copy.semanticsPrefix));
            expect(data.value, _said(0.9));
            expect(data.increasedValue, _said(1.0));
            expect(data.decreasedValue, _said(0.8));
            expect(_rateTextValues(), {'0.9x'});
          });
        },
      );

      testWidgets('given 已到上限 1.5 when 再 increase then 維持 1.5', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);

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
          await _pumpOpen(tester, mode);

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
    });

    group('${mode.name} 模式：收起與維持', () {
      testWidgets('given 面板開著 when 點面板外 then 收起，小按鈕數字維持改過的值', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.increase, 3);

          await _closeByTapOutside(tester, mode);

          expect(_wheel(tester), isNull, reason: '收起後不該還有轉盤');
          expect(find.text('慢'), findsNothing);
          expect(find.text('快'), findsNothing);
          expect(_buttonRate(), closeTo(1.3, 1e-9));
          final data = _buttonData(tester);
          expect(data, isNotNull);
          expect(data!.value, _said(1.3));
        });
      });

      testWidgets('given 面板開著 when 按返回鍵 then 收起，語速維持，按播放用該語速', (tester) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.decrease, 2);

          await _closeByBack(tester, mode);

          expect(_buttonRate(), closeTo(0.8, 1e-9));
          await _tapPlay(tester, mode);
          expect(audio.plays.single.rate, closeTo(0.8, 1e-9));
        });
      });

      testWidgets('given 面板開著 when 往下拉面板 then 收起，語速維持', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.increase, 4);

          await tester.fling(find.text(copy.label), const Offset(0, 600), 1500);
          await _pumpWheel(tester);

          expect(find.text(copy.label), findsNothing, reason: '往下拉後面板應收起');
          expect(_buttonRate(), closeTo(1.4, 1e-9));
        });
      });

      testWidgets('given 收起後 when 再點小按鈕 then 面板再開，轉盤停在先前選的語速', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.increase, 2);
          await _closeByTapOutside(tester, mode);

          await _openSheet(tester, mode);

          expect(_semanticRate(tester), closeTo(1.2, 1e-9));
          expect(_rateTextValues(), {'1.2x'});
        });
      });

      testWidgets('given 調成 0.7 when 換到下一題 then 小按鈕仍是 0.7x，按播放用 0.7', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.decrease, 3);
          await _closeByTapOutside(tester, mode);

          await tester.tap(find.text('opt-a'));
          await tester.pump();
          await tester.tap(find.text('下一題 →'));
          await tester.pumpAndSettle();
          expect(find.text('prompt 2'), findsOneWidget, reason: '應已換到第二題');

          expect(_buttonRate(), closeTo(0.7, 1e-9));
          await _tapPlay(tester, mode);
          expect(audio.plays.single.url, 'https://example.com/2.wav');
          expect(audio.plays.single.rate, closeTo(0.7, 1e-9));
        });
      });

      testWidgets('given 調成 1.3 when 離開作答畫面再重新進入 then 小按鈕仍是 1.3x，按播放用 1.3', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);
          await _step(tester, SemanticsAction.increase, 3);
          expect(_semanticRate(tester), closeTo(1.3, 1e-9));
          await _closeByTapOutside(tester, mode);

          await tester.pumpWidget(const SizedBox.shrink());
          final c = _controller();
          await pumpWithDisplayMode(tester, _view(c, audio), mode);
          await c.load();
          await tester.pump();

          expect(_buttonRate(), closeTo(1.3, 1e-9));
          await _tapPlay(tester, mode);
          expect(audio.plays.last.rate, closeTo(1.3, 1e-9));
          await _openSheet(tester, mode);
          expect(_semanticRate(tester), closeTo(1.3, 1e-9));
        });
      });
    });

    group('${mode.name} 模式：轉盤手勢', () {
      testWidgets('given 預設 1.0 when 往左大幅滑動 then 加快到上限 1.5，收起後按播放用 1.5', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);

          await tester.dragFrom(
            _dialCenter(tester, mode),
            const Offset(-600, 0),
          );
          await _pumpWheel(tester);

          expect(_semanticRate(tester), closeTo(1.5, 1e-9));
          expect(_rateTextValues(), {'1.5x'});
          await _closeByTapOutside(tester, mode);
          await _tapPlay(tester, mode);
          expect(audio.plays.single.rate, closeTo(1.5, 1e-9));
        });
      });

      testWidgets('given 預設 1.0 when 往右大幅滑動 then 放慢到下限 0.5，收起後按播放用 0.5', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);

          await tester.dragFrom(
            _dialCenter(tester, mode),
            const Offset(600, 0),
          );
          await _pumpWheel(tester);

          expect(_semanticRate(tester), closeTo(0.5, 1e-9));
          expect(_rateTextValues(), {'0.5x'});
          await _closeByTapOutside(tester, mode);
          await _tapPlay(tester, mode);
          expect(audio.plays.single.rate, closeTo(0.5, 1e-9));
        });
      });

      testWidgets(
        'given 預設 1.0 when 往左小幅滑動後放開 then 吸附在 0.1 的格點、比 1.0 大、且顯示與 Semantics 一致',
        (tester) async {
          await _withSemantics(tester, () async {
            await _pumpOpen(tester, mode);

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
            expect(_rateTextValues(), {'${rate.toStringAsFixed(1)}x'});
          });
        },
      );

      testWidgets('given 預設 1.0 when 往右小幅滑動後放開 then 吸附在格點且比 1.0 小', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);

          await tester.dragFrom(_dialCenter(tester, mode), const Offset(45, 0));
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

      testWidgets('given 往左滑到底 when 往右大幅滑回 then 回到下限，來回都停在範圍內', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);
          final center = _dialCenter(tester, mode);

          await tester.dragFrom(center, const Offset(-600, 0));
          await _pumpWheel(tester);
          expect(_semanticRate(tester), closeTo(1.5, 1e-9));
          await tester.dragFrom(center, const Offset(600, 0));
          await _pumpWheel(tester);

          expect(_semanticRate(tester), closeTo(0.5, 1e-9));
        });
      });

      testWidgets('given 預設 1.0 when 點指針右側的刻度 then 直接選到較大的值，收起後按播放用該值', (
        tester,
      ) async {
        await _withSemantics(tester, () async {
          final audio = await _pumpOpen(tester, mode);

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
          await _closeByTapOutside(tester, mode);
          await _tapPlay(tester, mode);
          expect(audio.plays.single.rate, closeTo(rate, 1e-9));
        });
      });

      testWidgets('given 預設 1.0 when 點指針左側的刻度 then 直接選到較小的值', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);

          await tester.tapAt(_dialCenter(tester, mode) - const Offset(60, 0));
          await _pumpWheel(tester);

          final rate = _semanticRate(tester)!;
          expect(rate, lessThan(1.0));
          expect(rate, greaterThanOrEqualTo(0.5));
        });
      });

      testWidgets('given 點越遠的刻度 when 比較 then 離指針越遠選到的值越極端', (tester) async {
        await _withSemantics(tester, () async {
          await _pumpOpen(tester, mode);
          final center = _dialCenter(tester, mode);

          await tester.tapAt(center + const Offset(40, 0));
          await _pumpWheel(tester);
          final near = _semanticRate(tester)!;
          await _step(tester, SemanticsAction.decrease, 10);
          await _step(tester, SemanticsAction.increase, 5);
          expect(_semanticRate(tester), closeTo(1.0, 1e-9));
          await tester.tapAt(center + const Offset(120, 0));
          await _pumpWheel(tester);
          final far = _semanticRate(tester)!;

          expect(near, greaterThan(1.0));
          expect(far, greaterThanOrEqualTo(near));
        });
      });
    });
  }

  group('模式切換', () {
    testWidgets('given 兒童模式面板開著 when 切到一般模式 then 標籤與 Semantics 立即換回原文，語速不變', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        await _pumpOpen(tester, DisplayMode.kids);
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

    testWidgets('given 兒童模式題卡 when 切到一般模式 then 小按鈕 Semantics label 換回原文，語速不變', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        await _pumpOpen(tester, DisplayMode.kids);
        await _step(tester, SemanticsAction.increase, 2);
        await _closeByTapOutside(tester, DisplayMode.kids);
        expect(_buttonData(tester)!.label, contains('調整說話快慢'));

        await displayModeController.setMode(DisplayMode.standard);
        await tester.pump();

        final data = _buttonData(tester);
        expect(data, isNotNull);
        expect(data!.label, contains('調整語速'));
        expect(data.label, isNot(contains('說話快慢')));
        expect(data.value, _said(1.2));
        expect(find.text('1.2x'), findsOneWidget);
      });
    });
  });

  group('精簡模式尺寸', () {
    testWidgets('given 精簡模式 when 量語速小按鈕 then 觸控高度至少 48', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.senior);

        final candidates = find.bySemanticsLabel(_wheelLabel);
        expect(_buttonData(tester), isNotNull, reason: '找不到語速小按鈕');
        var found = false;
        for (var i = 0; i < candidates.evaluate().length; i++) {
          final node = tester.getSemantics(candidates.at(i));
          final data = node.getSemanticsData();
          if (data.flagsCollection.isButton &&
              _rateValue.hasMatch(data.value)) {
            found = true;
            expect(
              tester.getSize(candidates.at(i)).height,
              greaterThanOrEqualTo(48),
            );
          }
        }
        expect(found, isTrue);
      });
    });

    testWidgets('given 精簡模式 when 量面板裡的轉盤 then 觸控高度至少 48', (tester) async {
      await _withSemantics(tester, () async {
        await _pumpOpen(tester, DisplayMode.senior);
        final wheel = _wheel(tester);
        expect(wheel, isNotNull, reason: '畫面上找不到語速轉盤');

        expect(tester.getSize(wheel!).height, greaterThanOrEqualTo(48));
      });
    });

    testWidgets('given 精簡模式 when 比小按鈕與標籤字級 then 都比一般模式大', (tester) async {
      await _withSemantics(tester, () async {
        await _pump(tester, DisplayMode.standard);
        final standardButton = tester.getSize(_buttonText()).height;
        await _openSheet(tester, DisplayMode.standard);
        final standardLabel = tester
            .widget<Text>(find.text('語速'))
            .style!
            .fontSize!;

        await _pump(tester, DisplayMode.senior);
        final seniorButton = tester.getSize(_buttonText()).height;
        await _openSheet(tester, DisplayMode.senior);
        final seniorLabel = tester
            .widget<Text>(find.text('語速'))
            .style!
            .fontSize!;

        expect(seniorButton, greaterThan(standardButton));
        expect(seniorLabel, greaterThan(standardLabel));
      });
    });
  });

  group('360dp 寬不溢出', () {
    for (final mode in _modes) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'given ${mode.name} 模式、系統字級 $scale when 360dp 寬顯示題卡、彈出面板並改值 then 都不溢出',
          (tester) async {
            await _withSemantics(tester, () async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              const size = Size(360, 640);
              await _pump(tester, mode, size: size);
              expect(
                find.text(_copy(mode).playLabel),
                findsOneWidget,
                reason: '確認播放鍵在畫面上',
              );
              expect(_rateTexts(), findsOneWidget, reason: '確認語速小按鈕在畫面上');
              expect(find.text('慢'), findsNothing, reason: '題卡上不常駐轉盤');
              expect(tester.takeException(), isNull, reason: '題卡播放列溢出');
              expect(
                tester.getRect(_rateTexts()).right,
                lessThanOrEqualTo(size.width),
                reason: '小按鈕在畫面寬度內',
              );

              await _openSheet(tester, mode);
              expect(find.text('慢'), findsOneWidget);
              expect(find.text('快'), findsOneWidget);
              expect(tester.takeException(), isNull, reason: '彈出面板溢出');
              for (final text in [_copy(mode).label, '慢', '快']) {
                final r = tester.getRect(find.text(text));
                expect(
                  r.left,
                  greaterThanOrEqualTo(0),
                  reason: '「$text」超出畫面左側',
                );
                expect(
                  r.right,
                  lessThanOrEqualTo(size.width),
                  reason: '「$text」超出畫面右側',
                );
              }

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

              await _closeByTapOutside(tester, mode);
              expect(tester.takeException(), isNull, reason: '收起後題卡溢出');
            });
          },
        );
      }
    }
  });
}
