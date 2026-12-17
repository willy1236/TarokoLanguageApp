// T-05 驗收測試：語速狀態的範圍、預設、無效值與持久化。
// 依任務卡「實作設計」：`lib/services/playback_rate_controller.dart` 的
// `PlaybackRateController`（ChangeNotifier，`double rate`、`load()`、`setRate()`），
// SharedPreferences 以 double 存，key 例為 `quiz_playback_rate`；範圍 0.5～1.5、
// 每格 0.1、預設 1.0，讀到範圍外或無效值回 1.0。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/services/playback_rate_controller.dart';

/// 十一格：0.5、0.6 … 1.5。
final _grid = [for (var i = 5; i <= 15; i++) i / 10];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
  });
}
