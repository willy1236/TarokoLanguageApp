// T-05 驗收測試：語速狀態的範圍、預設、無效值與持久化。
// 依任務卡「實作設計」：`lib/services/playback_rate_controller.dart` 的
// `PlaybackRateController`（ChangeNotifier，`double rate`、`load()`、`setRate()`），
// SharedPreferences 以 double 存，key 例為 `quiz_playback_rate`；範圍 0.5～1.5、
// 每格 0.1、預設 1.0，讀到範圍外或無效值回 1.0。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/services/playback_rate_controller.dart';

/// 只有「讀到無效值」的測試需要直接寫入儲存層，key 用任務卡舉例的名稱。
const _prefsKey = 'quiz_playback_rate';

/// 十一格：0.5、0.6 … 1.5。
final _grid = [for (var i = 5; i <= 15; i++) i / 10];

Future<PlaybackRateController> _loaded([
  Map<String, Object> stored = const {},
]) async {
  SharedPreferences.setMockInitialValues(stored);
  final controller = PlaybackRateController();
  await controller.load();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('預設', () {
    test('given 沒有存過語速 when load then rate 是 1.0', () async {
      final controller = await _loaded();

      expect(controller.rate, 1.0);
    });

    test('given 還沒 load when 讀 rate then 是 1.0', () {
      SharedPreferences.setMockInitialValues({});

      expect(PlaybackRateController().rate, 1.0);
    });
  });

  group('範圍與格距', () {
    for (final value in _grid) {
      test('given 設成 $value when 讀 rate then 就是 $value', () async {
        final controller = await _loaded();

        await controller.setRate(value);

        expect(controller.rate, closeTo(value, 1e-9));
      });
    }

    test('範圍內共 11 格，從 0.5 到 1.5 每格 0.1', () {
      expect(_grid, hasLength(11));
      expect(_grid.first, 0.5);
      expect(_grid.last, 1.5);
    });
  });

  group('無效值回 1.0', () {
    final invalid = <String, Object>{
      '低於下限 0.4': 0.4,
      '高於上限 1.6': 1.6,
      '遠高於上限 3.0': 3.0,
      '0': 0.0,
      '負值': -1.0,
      'NaN': double.nan,
      '無限大': double.infinity,
      '型別不對的字串': 'fast',
    };
    for (final entry in invalid.entries) {
      test('given 儲存的是${entry.key} when load then rate 回 1.0', () async {
        final controller = await _loaded({_prefsKey: entry.value});

        expect(controller.rate, 1.0);
      });
    }

    test('given 儲存的是範圍邊界 0.5 與 1.5 when load then 照用', () async {
      final low = await _loaded({_prefsKey: 0.5});
      final high = await _loaded({_prefsKey: 1.5});

      expect(low.rate, closeTo(0.5, 1e-9));
      expect(high.rate, closeTo(1.5, 1e-9));
    });
  });

  group('持久化', () {
    for (final value in _grid) {
      test(
        'given 把語速設成 $value when 重新建立 controller 並 load then 維持 $value',
        () async {
          SharedPreferences.setMockInitialValues({});
          final first = PlaybackRateController();
          await first.load();
          await first.setRate(value);

          final second = PlaybackRateController();
          await second.load();

          expect(second.rate, closeTo(value, 1e-9));
        },
      );
    }

    test('given 連續快速改值不等寫入完成 when 重新 load then 以最後一次為準', () async {
      SharedPreferences.setMockInitialValues({});
      final first = PlaybackRateController();
      await first.load();

      final writes = [
        first.setRate(0.6),
        first.setRate(1.4),
        first.setRate(0.8),
      ];
      await Future.wait(writes);

      expect(first.rate, closeTo(0.8, 1e-9));
      final second = PlaybackRateController();
      await second.load();
      expect(second.rate, closeTo(0.8, 1e-9));
    });
  });

  group('通知', () {
    test('given 有監聽者 when 改成不同的值 then 會通知', () async {
      final controller = await _loaded();
      var notified = 0;
      controller.addListener(() => notified++);

      await controller.setRate(0.7);

      expect(notified, greaterThanOrEqualTo(1));
    });
  });
}
