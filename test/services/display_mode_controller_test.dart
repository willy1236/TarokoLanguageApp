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

  group('setMode', () {
    test('given 初始狀態 when setMode 三種模式 then mode、isSenior、isKids 對應改變', () async {
      final c = DisplayModeController();
      await c.load();

      expect(c.mode, DisplayMode.standard);
      expect(c.isSenior, isFalse);
      expect(c.isKids, isFalse);

      await c.setMode(DisplayMode.senior);
      expect(c.mode, DisplayMode.senior);
      expect(c.isSenior, isTrue);
      expect(c.isKids, isFalse);

      await c.setMode(DisplayMode.kids);
      expect(c.mode, DisplayMode.kids);
      expect(c.isSenior, isFalse, reason: '精簡與兒童不能同時開');
      expect(c.isKids, isTrue);

      await c.setMode(DisplayMode.standard);
      expect(c.mode, DisplayMode.standard);
      expect(c.isSenior, isFalse);
      expect(c.isKids, isFalse);
    });

    test('given 目前是 kids when setMode 另一個模式 then notify 一次', () async {
      final c = DisplayModeController();
      await c.load();
      await c.setMode(DisplayMode.kids);

      var notified = 0;
      c.addListener(() => notified++);
      await c.setMode(DisplayMode.senior);

      expect(notified, 1);
    });

    test('given 目前是 senior when setMode 同一個值 then 不 notify', () async {
      final c = DisplayModeController();
      await c.load();
      await c.setMode(DisplayMode.senior);

      var notified = 0;
      c.addListener(() => notified++);
      await c.setMode(DisplayMode.senior);

      expect(notified, 0);
      expect(c.mode, DisplayMode.senior);
    });

    test('given 全新狀態 when setMode(standard) 同值 then 不 notify', () async {
      final c = DisplayModeController();
      await c.load();

      var notified = 0;
      c.addListener(() => notified++);
      await c.setMode(DisplayMode.standard);

      expect(notified, 0);
    });

    test('given 快速連續切換 when 最後一次切回 standard then 重開後是最後選的模式', () async {
      final c = DisplayModeController();
      await c.load();

      final a = c.setMode(DisplayMode.kids);
      final b = c.setMode(DisplayMode.senior);
      final d = c.setMode(DisplayMode.standard);
      await Future.wait([a, b, d]);

      expect(c.mode, DisplayMode.standard);
      expect((await _reopen()).mode, DisplayMode.standard);
    });
  });

  group('持久化', () {
    for (final mode in DisplayMode.values) {
      test('given setMode(${mode.name}) when 重新 load then 維持 ${mode.name}', () async {
        final c = DisplayModeController();
        await c.load();
        await c.setMode(mode);

        final reopened = await _reopen();

        expect(reopened.mode, mode);
      });
    }

    test('given 從沒存過任何設定 when load then 是 standard 並 notify', () async {
      final c = DisplayModeController();
      var notified = 0;
      c.addListener(() => notified++);

      await c.load();

      expect(c.mode, DisplayMode.standard);
      expect(notified, greaterThanOrEqualTo(1));
    });
  });

  group('舊 senior_mode_enabled 遷移', () {
    test('given 舊 key 為 true 且沒有新設定 when load then 是 senior', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: true});

      final c = await _reopen();

      expect(c.mode, DisplayMode.senior);
      expect(c.isSenior, isTrue);
    });

    test('given 舊 key 為 false 且沒有新設定 when load then 是 standard', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: false});

      final c = await _reopen();

      expect(c.mode, DisplayMode.standard);
    });

    test('given 沒有舊 key 也沒有新設定 when load then 是 standard', () async {
      SharedPreferences.setMockInitialValues({});

      final c = await _reopen();

      expect(c.mode, DisplayMode.standard);
    });

    test('given 舊 key 為 true 已遷移 when 之後舊 key 被改成 false 並重開 then 仍是 senior（新設定已寫入）', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: true});
      await _reopen();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_legacySeniorKey, false);
      final reopened = await _reopen();

      expect(reopened.mode, DisplayMode.senior);
    });

    test('given 已選 kids 且舊 key 為 true when 重開 then 以新設定為準仍是 kids', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: true});
      final c = await _reopen();
      await c.setMode(DisplayMode.kids);

      final reopened = await _reopen();

      expect(reopened.mode, DisplayMode.kids);
    });

    test('given 遷移後 when 切到 standard 並重開 then 不會被舊 key 拉回 senior', () async {
      SharedPreferences.setMockInitialValues({_legacySeniorKey: true});
      final c = await _reopen();
      await c.setMode(DisplayMode.standard);

      final reopened = await _reopen();

      expect(reopened.mode, DisplayMode.standard);
    });
  });
}
