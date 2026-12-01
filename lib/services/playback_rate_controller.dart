import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 作答畫面的發音語速：0.5～1.5 倍、每格 0.1、預設 1.0，跨題、跨畫面與重開 App 維持。
class PlaybackRateController extends ChangeNotifier {
  static const _prefsKey = 'quiz_playback_rate';

  static const double min = 0.5;
  static const double max = 1.5;
  static const double defaultRate = 1.0;

  /// 十一格：0.5、0.6 … 1.5。
  static final List<double> steps = [for (var i = 5; i <= 15; i++) i / 10];

  double _rate = defaultRate;
  double get rate => _rate;

  /// 範圍內取最近的格點；範圍外或非有限數值回 null。
  static double? _snap(Object? value) {
    if (value is! double || !value.isFinite) return null;
    final tenths = (value * 10).round();
    if (tenths < 5 || tenths > 15) return null;
    return tenths / 10;
  }

  /// App 啟動時呼叫一次，從本機還原上次的語速；讀到無效值回預設。
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _rate = _snap(prefs.get(_prefsKey)) ?? defaultRate;
    notifyListeners();
  }

  int _writeGen = 0;

  /// 超出範圍的值夾到邊界、對齊格點；與目前相同時不通知也不寫入。
  Future<void> setRate(double value) async {
    final next = _snap(value.clamp(min, max).toDouble())!;
    if (next == _rate) return;
    _rate = next;
    notifyListeners();
    // 快速連續改值時，只讓最後一次呼叫寫入，避免較早的寫入晚完成而蓋掉新值
    final gen = ++_writeGen;
    final prefs = await SharedPreferences.getInstance();
    if (gen != _writeGen) return;
    await prefs.setDouble(_prefsKey, next);
  }
}

final playbackRateController = PlaybackRateController();
