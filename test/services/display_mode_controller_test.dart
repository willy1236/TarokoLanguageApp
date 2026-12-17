// T-01 驗收測試：DisplayModeController 的模式狀態、持久化與舊精簡模式設定遷移。
// 介面來自 docs/tickets/2026-12-01_兒童模式_任務拆解.md T-01「介面（共用）」。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/services/display_mode_controller.dart';

const _legacySeniorKey = 'senior_mode_enabled';

/// 模擬重開 App：用全新的 controller 重新讀本機資料。
Future<DisplayModeController> _reopen() async {
  final c = DisplayModeController();
  await c.load();
  return c;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => displayModeController.setMode(DisplayMode.standard));
  });

  group('持久化', () {
    for (final mode in DisplayMode.values) {
      test(
        'given setMode(${mode.name}) when 重新 load then 維持 ${mode.name}',
        () async {
          final c = DisplayModeController();
          await c.load();
          await c.setMode(mode);

          final reopened = await _reopen();

          expect(reopened.mode, mode);
        },
      );
    }
  });

  group('舊 senior_mode_enabled 遷移', () {
    test('given 舊 key 為 true 且沒有新設定 when load then 是 senior', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: true});

      final c = await _reopen();

      expect(c.mode, DisplayMode.senior);
      expect(c.isSenior, isTrue);
    });
  });
}
