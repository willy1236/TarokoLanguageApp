// 補資料頁的顯示模式三選一：選中有標示、點選會切換、不再出現精簡模式 Switch。
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/auth/complete_profile_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    stubCommonChannels();
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  });
  tearDown(() {
    restoreHttp();
    UserService.clearCache();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      wrapScreen(CompleteProfileScreen(readGoogleName: () => '阿華')),
    );
  }

  testWidgets('given 補資料頁 when 顯示 then 一般／精簡／兒童三個選項，目前模式為選中', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);

    for (final label in ['一般', '精簡', '兒童']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('精簡模式'), findsNothing);
    expect(find.text('之後可在個人頁更改'), findsOneWidget);
    bool selected(String label) =>
        tester
            .getSemantics(find.text(label))
            .getSemanticsData()
            .flagsCollection
            .isSelected ==
        Tristate.isTrue;
    expect(selected('一般'), isTrue);
    expect(selected('精簡'), isFalse);
    expect(selected('兒童'), isFalse);
    handle.dispose();
  });

  for (final (label, target) in [
    ('精簡', DisplayMode.senior),
    ('兒童', DisplayMode.kids),
    ('一般', DisplayMode.standard),
  ]) {
    testWidgets('given 補資料頁 when 點「$label」 then 模式變 ${target.name}', (
      tester,
    ) async {
      await displayModeController.setMode(
        target == DisplayMode.standard
            ? DisplayMode.kids
            : DisplayMode.standard,
      );
      await open(tester);

      await tester.tap(find.text(label));
      await tester.pump();

      expect(displayModeController.mode, target);
    });
  }
}
