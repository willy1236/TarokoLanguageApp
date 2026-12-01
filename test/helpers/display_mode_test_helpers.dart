// 顯示模式相關 widget test 的共用樣板。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/services/display_mode_controller.dart';

/// 把全域模式設成 [mode]，並以 [DisplayModeScope] 包住 `MaterialApp(home: widget)` 後 pump。
///
/// 結束時用 `addTearDown` 把模式還原成 [DisplayMode.standard]，避免後續直接
/// pump `MaterialApp(home: X)` 的測試繼承兒童模式。呼叫前測試需先
/// `SharedPreferences.setMockInitialValues`。
Future<void> pumpWithDisplayMode(
  WidgetTester tester,
  Widget widget,
  DisplayMode mode,
) async {
  addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  await displayModeController.setMode(mode);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) =>
          DisplayModeScope(notifier: displayModeController, child: child!),
      home: widget,
    ),
  );
}
