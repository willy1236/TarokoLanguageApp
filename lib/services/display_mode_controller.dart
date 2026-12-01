import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 顯示模式：一般、精簡（放大字級與簡化版面）、兒童（沿用一般版面，文案換成口語版）。
/// 三選一，精簡與兒童不會同時開。
enum DisplayMode { standard, senior, kids }

/// 顯示模式的持久化與全域狀態。讀寫 SharedPreferences 與非同步載入的細節
/// 都封裝在內部，呼叫端只用 [mode]、[isSenior]、[isKids] 與 [setMode]。
class DisplayModeController extends ChangeNotifier {
  static const _prefsKey = 'display_mode';

  // 改版前的精簡模式開關。只在新 key 不存在時讀一次來遷移，之後不再依賴。
  static const _legacySeniorKey = 'senior_mode_enabled';

  DisplayMode _mode = DisplayMode.standard;
  DisplayMode get mode => _mode;
  bool get isSenior => _mode == DisplayMode.senior;
  bool get isKids => _mode == DisplayMode.kids;

  /// App 啟動時呼叫一次，從本機還原上次的模式。
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    final restored = DisplayMode.values.where((m) => m.name == stored);
    if (restored.isNotEmpty) {
      _mode = restored.first;
    } else {
      _mode = (prefs.getBool(_legacySeniorKey) ?? false)
          ? DisplayMode.senior
          : DisplayMode.standard;
      // 寫回新 key，之後舊 key 被改動也不影響。
      await prefs.setString(_prefsKey, _mode.name);
    }
    notifyListeners();
  }

  int _writeGen = 0;

  Future<void> setMode(DisplayMode value) async {
    if (_mode == value) return;
    _mode = value;
    notifyListeners();
    // 快速連續切換時，只讓最後一次呼叫寫入，避免較早的寫入晚完成而蓋掉新值
    final gen = ++_writeGen;
    final prefs = await SharedPreferences.getInstance();
    if (gen != _writeGen) return;
    await prefs.setString(_prefsKey, value.name);
  }
}

final displayModeController = DisplayModeController();

/// 讓 route 裡的 widget 透過 context 讀模式時自動訂閱重建。
/// 放在 `MaterialApp.builder` 最外層，這樣 Navigator 推出的 route 也在它底下。
class DisplayModeScope extends InheritedNotifier<DisplayModeController> {
  const DisplayModeScope({
    super.key,
    required DisplayModeController super.notifier,
    required super.child,
  });
}

extension DisplayModeContext on BuildContext {
  DisplayModeController get _displayMode =>
      dependOnInheritedWidgetOfExactType<DisplayModeScope>()?.notifier ??
      displayModeController;

  bool get isKidsMode => _displayMode.isKids;

  /// 兒童模式回 [kids]，其他模式回 [standard]，模式切換時呼叫端自動重建。
  /// 只能在 `build` 期間呼叫：`initState`、欄位初始化式與 callback 要改用
  /// [pickModeText]，`initState` 期間註冊依賴會觸發 Flutter 的 assert。
  String modeText(String standard, {required String kids}) =>
      isKidsMode ? kids : standard;
}

/// 不註冊依賴的讀法，文字在呼叫當下決定，之後切換模式不會更新已產生的文字。
/// 給 `initState`、欄位初始化式、callback 與 SnackBar 使用；`build` 中用
/// [DisplayModeContext.modeText]。
String pickModeText(String standard, {required String kids}) =>
    displayModeController.isKids ? kids : standard;

extension DisplayModeLabel on DisplayMode {
  String get label => switch (this) {
    DisplayMode.standard => '一般',
    DisplayMode.senior => '精簡',
    DisplayMode.kids => '兒童',
  };

  IconData get icon => switch (this) {
    DisplayMode.standard => Icons.grid_view_rounded,
    DisplayMode.senior => Icons.accessibility_new_rounded,
    DisplayMode.kids => Icons.child_care_rounded,
  };
}
