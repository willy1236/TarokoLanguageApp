// T-01 驗收測試：首頁在三種顯示模式下的文案、三選一入口面板、兒童模式 360dp 不溢出。
// 文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md「首頁」段。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/home/home_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

Widget _home({
  bool checkedInToday = false,
  int checkinStreak = 0,
  int weeklyCheckinCount = 0,
  bool weeklyBonusEarned = false,
}) => MaterialApp(
  builder: (context, child) =>
      DisplayModeScope(notifier: displayModeController, child: child!),
  home: Scaffold(
    body: HomeScreen(
      displayName: 'Yudaw',
      checkedInToday: checkedInToday,
      checkinStreak: checkinStreak,
      weeklyCheckinCount: weeklyCheckinCount,
      weeklyBonusEarned: weeklyBonusEarned,
      onNavigateToTab: (index, {subTab}) {},
    ),
  ),
);

Future<void> _pumpHome(
  WidgetTester tester,
  DisplayMode mode, {
  Size size = const Size(414, 1000),
  bool checkedInToday = false,
  int checkinStreak = 0,
  int weeklyCheckinCount = 0,
  bool weeklyBonusEarned = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await displayModeController.setMode(mode);
  await tester.pumpWidget(
    _home(
      checkedInToday: checkedInToday,
      checkinStreak: checkinStreak,
      weeklyCheckinCount: weeklyCheckinCount,
      weeklyBonusEarned: weeklyBonusEarned,
    ),
  );
}

Finder _richText(String text) => find.text(text, findRichText: true);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  });

  group('首頁文案', () {
    testWidgets('given 兒童模式 when 顯示首頁 then 功能卡與問候是對照表的兒童版', (tester) async {
      await _pumpHome(tester, DisplayMode.kids);

      for (final text in [
        '學族語',
        '每天學一句，先從打招呼開始',
        '看影片',
        '聽部落的故事',
        '視訊聊天',
        '跟 rudan 聊聊天',
        '廣場',
        '看看大家在做什麼',
        '活動',
        '一起去部落玩',
        'Yudaw，今天想學什麼呢？',
      ]) {
        expect(find.text(text), findsOneWidget, reason: '兒童模式缺少「$text」');
      }
      for (final text in ['族語學習', '一天一句·從問候開始', '文化影音', '視訊', 'Yudaw，今天學什麼？']) {
        expect(find.text(text), findsNothing, reason: '兒童模式不該出現原文「$text」');
      }
    });

    testWidgets('given standard 模式 when 顯示首頁 then 維持原文', (tester) async {
      await _pumpHome(tester, DisplayMode.standard);

      for (final text in [
        '族語學習',
        '一天一句·從問候開始',
        '文化影音',
        '部落故事與傳統知識',
        '視訊',
        '和 rudan 一對一',
        '族人的動態',
        '部落聚會與走讀',
        'Yudaw，今天學什麼？',
      ]) {
        expect(find.text(text), findsOneWidget, reason: 'standard 缺少原文「$text」');
      }
      expect(find.text('學族語'), findsNothing);
    });

    // 改版前（96b9fd2）精簡首頁只排「廣場、活動、視訊、文化影音」四張卡，
    // 不含「族語學習」，卡片只顯示中文名、不顯示副標。
    testWidgets('given senior 模式 when 顯示首頁 then 維持改版前精簡首頁的文字', (tester) async {
      await _pumpHome(tester, DisplayMode.senior);

      for (final text in ['廣場', '活動', '視訊', '文化影音', 'Yudaw，今天學什麼？']) {
        expect(find.text(text), findsOneWidget, reason: 'senior 缺少原文「$text」');
      }
      expect(find.text('族語學習'), findsNothing, reason: '精簡首頁沒有族語學習卡');
      for (final text in [
        '一天一句·從問候開始',
        '部落故事與傳統知識',
        '和 rudan 一對一',
        '族人的動態',
        '部落聚會與走讀',
      ]) {
        expect(find.text(text), findsNothing, reason: '精簡卡片不顯示副標「$text」');
      }
      for (final text in [
        '學族語',
        '每天學一句，先從打招呼開始',
        '看影片',
        '聽部落的故事',
        '視訊聊天',
        '跟 rudan 聊聊天',
        '看看大家在做什麼',
        '一起去部落玩',
        'Yudaw，今天想學什麼呢？',
      ]) {
        expect(find.text(text), findsNothing, reason: 'senior 不該出現兒童版「$text」');
      }
    });

    testWidgets('given 已開著的首頁 when 一般切到兒童再切回 then 文案立即跟著換', (tester) async {
      await _pumpHome(tester, DisplayMode.standard);
      expect(find.text('族語學習'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.kids);
      await tester.pump();
      expect(find.text('學族語'), findsOneWidget);
      expect(find.text('族語學習'), findsNothing);

      await displayModeController.setMode(DisplayMode.standard);
      await tester.pump();
      expect(find.text('族語學習'), findsOneWidget);
      expect(find.text('學族語'), findsNothing);
    });

    testWidgets('given 兒童模式 未簽到、有連續天數 when 顯示今日進度卡 then 簽到文案換成打卡', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        DisplayMode.kids,
        weeklyCheckinCount: 3,
        checkinStreak: 5,
      );

      expect(_richText('這星期打卡 3/7 天'), findsOneWidget);
      expect(find.text('再打卡 4 天，就能多拿 +50 小米幣'), findsOneWidget);
      expect(find.text('每天打卡 +50，已經連續 5 天了'), findsOneWidget);
      expect(find.text('打卡'), findsOneWidget);
    });

    testWidgets('given 兒童模式 沒有連續天數 when 顯示今日進度卡 then 「每天打卡拿 +50 小米幣」', (
      tester,
    ) async {
      await _pumpHome(tester, DisplayMode.kids);

      expect(find.text('每天打卡拿 +50 小米幣'), findsOneWidget);
    });

    testWidgets('given 兒童模式 今天已簽到且集滿 7 天 when 顯示今日進度卡 then 已簽到與週獎勵換成兒童版', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        DisplayMode.kids,
        checkedInToday: true,
        weeklyCheckinCount: 7,
        weeklyBonusEarned: true,
      );

      expect(find.text('今天打卡了'), findsOneWidget);
      expect(find.text('這星期 7 天都打卡了！拿到 +50 小米幣'), findsOneWidget);
    });

    testWidgets('given 一般模式 when 顯示今日進度卡 then 簽到文案維持原文', (tester) async {
      await _pumpHome(
        tester,
        DisplayMode.standard,
        weeklyCheckinCount: 3,
        checkinStreak: 5,
      );

      expect(_richText('本週簽到 3/7 天'), findsOneWidget);
      expect(find.text('再簽到 4 天，本週集滿再得 +50 小米幣'), findsOneWidget);
      expect(find.text('每日簽到 +50 · 已連續 5 天'), findsOneWidget);
      expect(find.text('立即簽到'), findsOneWidget);
      expect(find.text('打卡'), findsNothing);
    });
  });

  group('兒童模式版面', () {
    for (final size in [const Size(360, 1000), const Size(360, 640)]) {
      testWidgets(
        'given 兒童模式 when ${size.width.toInt()}x${size.height.toInt()} 顯示首頁 then 不溢出',
        (tester) async {
          await _pumpHome(
            tester,
            DisplayMode.kids,
            size: size,
            weeklyCheckinCount: 3,
            checkinStreak: 5,
          );

          expect(tester.takeException(), isNull);

          final scrollable = find.byType(SingleChildScrollView);
          if (scrollable.evaluate().isNotEmpty) {
            await tester.drag(scrollable.first, const Offset(0, -600));
            await tester.pumpAndSettle();
          }
          for (final zh in ['廣場', '活動']) {
            expect(find.text(zh), findsWidgets, reason: '$zh 標題不見了');
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('given 兒童模式 when 顯示首頁 then 五張卡的族語名都在', (tester) async {
      await _pumpHome(tester, DisplayMode.kids, size: const Size(360, 1000));

      for (final truku in [
        'KARI TRUKU',
        'LNGLUNGAN',
        'PGKALA',
        'ALANG',
        'SMRATUC',
      ]) {
        expect(find.text(truku), findsOneWidget, reason: '$truku 不見了');
      }
    });
  });

  group('首頁模式圖示與三選一面板', () {
    final iconByMode = {
      DisplayMode.standard: Icons.grid_view_rounded,
      DisplayMode.senior: Icons.accessibility_new_rounded,
      DisplayMode.kids: Icons.child_care_rounded,
    };

    for (final entry in iconByMode.entries) {
      testWidgets('given ${entry.key.name} 模式 when 顯示首頁 then 模式圖示只有對應的那一個', (
        tester,
      ) async {
        await _pumpHome(tester, entry.key);

        for (final other in iconByMode.entries) {
          expect(
            find.byIcon(other.value),
            other.key == entry.key ? findsOneWidget : findsNothing,
            reason: '${entry.key.name} 模式下的 ${other.key.name} 圖示',
          );
        }
      });
    }

    testWidgets('given 任一模式 when 顯示首頁 then 圖示的 Tooltip 與 Semantics 是「切換顯示模式」', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpHome(tester, DisplayMode.standard);

      expect(find.byTooltip('切換顯示模式'), findsOneWidget);
      expect(find.bySemanticsLabel('切換顯示模式'), findsWidgets);
      handle.dispose();
    });

    testWidgets('given 一般模式 when 按下模式圖示 then 出現一般／精簡／兒童三選一面板', (tester) async {
      await _pumpHome(tester, DisplayMode.standard);
      for (final label in ['一般', '精簡', '兒童']) {
        expect(find.text(label), findsNothing, reason: '面板開啟前不該有「$label」');
      }

      await tester.tap(find.byTooltip('切換顯示模式'));
      await tester.pumpAndSettle();

      for (final label in ['一般', '精簡', '兒童']) {
        expect(find.text(label), findsOneWidget, reason: '面板缺少「$label」');
      }
      expect(
        displayModeController.mode,
        DisplayMode.standard,
        reason: '只開面板不該改模式',
      );
    });

    for (final (label, target, tip) in [
      ('一般', DisplayMode.standard, '已切換為一般模式'),
      ('精簡', DisplayMode.senior, '已切換為精簡模式'),
      ('兒童', DisplayMode.kids, '已切換為兒童模式'),
    ]) {
      testWidgets(
        'given 面板開啟 when 選「$label」 then 模式變 ${target.name} 並出現「$tip」',
        (tester) async {
          // 從與目標不同的模式出發，避免同值不切換
          final start = target == DisplayMode.standard
              ? DisplayMode.kids
              : DisplayMode.standard;
          await _pumpHome(tester, start);

          await tester.tap(find.byTooltip('切換顯示模式'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));

          expect(displayModeController.mode, target);
          expect(find.text(tip), findsOneWidget);
        },
      );
    }

    testWidgets('given 兒童模式 when 從面板再選兒童 then 模式不變且不出現切換提示', (tester) async {
      await _pumpHome(tester, DisplayMode.kids);

      await tester.tap(find.byTooltip('切換顯示模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('兒童'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(displayModeController.mode, DisplayMode.kids);
      expect(find.textContaining('已切換為'), findsNothing);
    });

    testWidgets('given 一般模式 when 從面板選兒童 then 首頁文案立即換成兒童版、圖示換成 child_care', (
      tester,
    ) async {
      await _pumpHome(tester, DisplayMode.standard);

      await tester.tap(find.byTooltip('切換顯示模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('兒童'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('學族語'), findsOneWidget);
      expect(find.byIcon(Icons.child_care_rounded), findsOneWidget);
      expect(find.byIcon(Icons.grid_view_rounded), findsNothing);
    });
  });
}
