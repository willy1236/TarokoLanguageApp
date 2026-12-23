// 介面動畫：數字累加的起點與終點、「減少動態效果」直接到最後的樣子且不留重複動畫、
// 篩選切換時寬度不變、Android 換頁與底部分頁切換途中不露出底色。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/core/theme/app_theme.dart';
import 'package:flutter_application_1/shared/widgets/animated_count.dart';
import 'package:flutter_application_1/shared/widgets/cross_fade_indexed_stack.dart';
import 'package:flutter_application_1/shared/widgets/fade_in.dart';
import 'package:flutter_application_1/shared/widgets/filter_pill.dart';
import 'package:flutter_application_1/shared/widgets/weave_loader.dart';

void main() {
  Widget app(Widget child, {bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('數字：載入完直接顯示，之後變動才累加', (tester) async {
    await tester.pumpWidget(app(const AnimatedCount(value: null)));
    await tester.pumpWidget(app(const AnimatedCount(value: 500)));
    expect(find.text('500'), findsOneWidget, reason: '不從 0 跑起');

    await tester.pumpWidget(app(const AnimatedCount(value: 550)));
    await tester.pump(const Duration(milliseconds: 100));
    final shown = int.parse(tester.widget<Text>(find.byType(Text)).data!);
    expect(shown, inExclusiveRange(500, 550));
    await tester.pumpAndSettle();
    expect(find.text('550'), findsOneWidget);
  });

  testWidgets('減少動態效果：數字、淡入直接到位，載入動畫靜止', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            AnimatedCount(value: 8, from: 0, suffix: ' / 10'),
            FadeIn(child: Text('內容')),
            WeaveLoader(),
          ],
        ),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    expect(find.text('8 / 10'), findsOneWidget);
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('內容'), matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1);
    // 還有重複播放的動畫時，這裡會逾時。
    await tester.pumpAndSettle();
  });

  testWidgets('篩選 pill 選中前後寬度相同', (tester) async {
    Widget pill(bool selected) =>
        app(FilterPill(label: '全部', selected: selected, onTap: () {}));
    await tester.pumpWidget(pill(false));
    final before = tester.getSize(find.byType(FilterPill));
    await tester.pumpWidget(pill(true));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(FilterPill)), before);
  });

  testWidgets('Android 換頁：進出途中舊頁都完全不透明', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('新頁')),
              ),
            ),
            child: const Text('舊頁'),
          ),
        ),
      ),
    );

    void expectOldPageOpaque() {
      final fades = tester.widgetList<FadeTransition>(
        find.ancestor(
          of: find.text('舊頁', skipOffstage: false),
          matching: find.byType(FadeTransition, skipOffstage: false),
        ),
      );
      expect(fades.map((f) => f.opacity.value), everyElement(1.0));
    }

    await tester.tap(find.text('舊頁'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      expectOldPageOpaque();
    }
    await tester.pumpAndSettle();
    expect(find.text('新頁'), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      expectOldPageOpaque();
    }
    await tester.pumpAndSettle();
    expect(find.text('新頁'), findsNothing);
  });

  testWidgets('分頁切換：途中底下那頁完全不透明，切完只剩新分頁且狀態保留', (tester) async {
    Widget tabs(int index) => app(
      CrossFadeIndexedStack(
        index: index,
        children: const [
          TextField(key: ValueKey('甲')),
          Text('乙'),
          Text('丙'),
        ],
      ),
    );
    double opacityOf(Finder page) => tester
        .widget<FadeTransition>(
          find.ancestor(of: page, matching: find.byType(FadeTransition)).first,
        )
        .opacity
        .value;
    final first = find.byKey(const ValueKey('甲'));

    await tester.pumpWidget(tabs(0));
    await tester.enterText(first, '打到一半');

    // 往後切：新分頁在上層淡入；往前切：舊分頁在上層淡出。底層都是甲。
    for (final (index, upper) in [(1, find.text('乙')), (0, find.text('乙'))]) {
      await tester.pumpWidget(tabs(index));
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacityOf(first), 1);
      expect(opacityOf(upper), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
    }

    expect(find.text('乙'), findsNothing);
    expect(find.text('打到一半'), findsOneWidget);
  });
}
