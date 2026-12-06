// QuizScopeLevelPicker：單字與聽力測驗頁共用的範圍卡、級別膠囊與開始鈕。
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/level_info.dart';
import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/screens/learn/quiz_scope_level_picker.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';

// 初級：只有單字夠；中級：只有句子夠；高級：兩類都夠。
const _levels = [
  LevelInfo(level: '初級', wordCount: 100, sentenceCount: 5),
  LevelInfo(level: '中級', wordCount: 3, sentenceCount: 100),
  LevelInfo(level: '高級', wordCount: 50, sentenceCount: 50),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final started = <(String, QuizScope)>[];

  Future<void> pumpPicker(
    WidgetTester tester, {
    bool showCounts = true,
    String? recommended,
    DisplayMode mode = DisplayMode.standard,
    Size size = const Size(414, 1800),
    double textScale = 1.0,
  }) async {
    usePhoneSurface(tester, size: size);
    started.clear();
    await pumpWithDisplayMode(
      tester,
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: QuizScopeLevelPicker(
              levels: _levels,
              scopeSubtitle: (_, scope) => '說明 ${scope.name}',
              emptyText: '沒有級別',
              showCounts: showCounts,
              recommendedLevel: recommended,
              onStart: (level, scope) => started.add((level, scope)),
            ),
          ),
        ),
      ),
      mode,
    );
  }

  Finder chip(String level) => find.widgetWithText(QuizLevelChip, level);
  Finder card(QuizScope scope) =>
      find.byWidgetPredicate((w) => w is QuizScopeCard && w.scope == scope);
  bool chipSelected(WidgetTester t, String level) =>
      t.widget<QuizLevelChip>(chip(level)).selected;
  Finder startButton() => find.text('開始測驗');

  Future<void> tapAndPump(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pump();
  }

  testWidgets('範圍卡與膠囊的 selected 語意跟著選取', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPicker(tester);

    bool selected(Finder f) => tester
        .getSemantics(f)
        // ignore: deprecated_member_use
        .hasFlag(SemanticsFlag.isSelected);

    expect(selected(card(QuizScope.word)), isTrue);
    expect(selected(card(QuizScope.sentence)), isFalse);

    await tapAndPump(tester, chip('初級'));
    expect(selected(chip('初級')), isTrue);
    expect(selected(chip('高級')), isFalse);
    handle.dispose();
  });

  testWidgets('題庫不足的級別變灰、沒有點擊語意、點了不選', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPicker(tester);

    // 預設範圍「單字」，中級只有 3 個單字。
    expect(
      tester
          .getSemantics(chip('中級'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );
    expect(tester.widget<QuizLevelChip>(chip('中級')).enabled, isFalse);
    await tapAndPump(tester, chip('中級'));
    expect(chipSelected(tester, '中級'), isFalse);
    handle.dispose();
  });

  testWidgets('換範圍後選中的級別變不足就取消選取、開始鈕停用', (tester) async {
    await pumpPicker(tester);

    await tapAndPump(tester, chip('初級'));
    expect(chipSelected(tester, '初級'), isTrue);
    await tapAndPump(tester, startButton());
    expect(started, [('初級', QuizScope.word)]);

    await tapAndPump(tester, card(QuizScope.sentence));
    expect(chipSelected(tester, '初級'), isFalse);
    await tapAndPump(tester, startButton());
    expect(started.length, 1, reason: '沒有選中級別時開始鈕不該送出');

    // 換回單字後不會自動恢復選取。
    await tapAndPump(tester, card(QuizScope.word));
    expect(chipSelected(tester, '初級'), isFalse);
  });

  testWidgets('換範圍後選中的級別仍可開始就保留選取', (tester) async {
    await pumpPicker(tester);

    await tapAndPump(tester, chip('高級'));
    await tapAndPump(tester, card(QuizScope.mixed));
    expect(chipSelected(tester, '高級'), isTrue);
    await tapAndPump(tester, startButton());
    expect(started, [('高級', QuizScope.mixed)]);
  });

  testWidgets('不預設選級別，推薦等級只加星號與語意', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPicker(tester, recommended: '初級');

    expect(chipSelected(tester, '初級'), isFalse);
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.bySemanticsLabel('初級，推薦'), findsOneWidget);
    await tapAndPump(tester, startButton());
    expect(started, isEmpty);
    handle.dispose();
  });

  testWidgets('題數列只顯示選中級別，依範圍顯示單字數、句子數或兩者', (tester) async {
    await pumpPicker(tester);
    expect(find.textContaining('個單字'), findsNothing);
    expect(find.textContaining('個句子'), findsNothing);

    await tapAndPump(tester, chip('高級'));
    expect(find.text('50 個單字'), findsOneWidget);

    await tapAndPump(tester, card(QuizScope.sentence));
    expect(find.text('50 個句子'), findsOneWidget);

    await tapAndPump(tester, card(QuizScope.mixed));
    expect(find.text('50 個單字・50 個句子'), findsOneWidget);
  });

  testWidgets('showCounts 為 false 時不顯示題數列', (tester) async {
    await pumpPicker(tester, showCounts: false);

    await tapAndPump(tester, chip('高級'));
    expect(find.textContaining('個單字'), findsNothing);
  });

  for (final mode in DisplayMode.values) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('360 寬、${mode.name} 模式、字級 $scale 不溢出', (tester) async {
        await pumpPicker(
          tester,
          mode: mode,
          size: const Size(360, 2400),
          textScale: scale,
          recommended: '初級',
        );
        await tapAndPump(tester, chip('高級'));
        await tapAndPump(tester, card(QuizScope.mixed));

        expect(tester.takeException(), isNull);
      });
    }
  }
}
