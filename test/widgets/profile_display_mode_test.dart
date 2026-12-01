// 個人頁「App 設定」的顯示模式三選一：選中標示正確、點選會切換。
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/profile/profile_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/user_service.dart';
import 'package:flutter_application_1/shared/widgets/filter_pill.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  Future<void> open(WidgetTester tester, DisplayMode mode) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpWithDisplayMode(tester, const ProfileScreen(), mode);
    await tester.scrollUntilVisible(
      find.text('顯示模式'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Finder pill(String label) =>
      find.widgetWithText(FilterPill, label, skipOffstage: false);

  bool isSelected(WidgetTester tester, String label) =>
      tester
          .getSemantics(pill(label))
          .getSemanticsData()
          .flagsCollection
          .isSelected ==
      Tristate.isTrue;

  for (final mode in DisplayMode.values) {
    testWidgets('given ${mode.name} 模式 when 顯示 then 只有「${mode.label}」是選中', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, mode);

      expect(find.text('精簡模式'), findsNothing, reason: '舊的精簡模式開關列已改成顯示模式');
      for (final m in DisplayMode.values) {
        expect(pill(m.label), findsOneWidget, reason: '缺少「${m.label}」');
        expect(
          isSelected(tester, m.label),
          m == mode,
          reason: '${mode.name} 模式下「${m.label}」的選中狀態',
        );
      }
      handle.dispose();
    });
  }

  for (final (label, target) in [
    ('一般', DisplayMode.standard),
    ('精簡', DisplayMode.senior),
    ('兒童', DisplayMode.kids),
  ]) {
    testWidgets('given 另一個模式 when 點「$label」 then 模式變 ${target.name} 且選中標示跟著換', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final start = target == DisplayMode.standard
          ? DisplayMode.kids
          : DisplayMode.standard;
      await open(tester, start);

      await tester.tap(pill(label));
      await tester.pumpAndSettle();

      expect(displayModeController.mode, target);
      expect(isSelected(tester, label), isTrue);
      for (final m in DisplayMode.values.where((m) => m != target)) {
        expect(isSelected(tester, m.label), isFalse, reason: '「${m.label}」');
      }
      handle.dispose();
    });
  }
}
