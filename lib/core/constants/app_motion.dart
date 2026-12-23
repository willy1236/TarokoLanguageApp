import 'package:flutter/widgets.dart';

/// 全 App 介面動畫的時間與曲線，畫面不要自己寫毫秒數。
///
/// 動畫只用來銜接狀態變化，要短、不擋操作。時間一律從這裡的函式取：
/// 手機開了「減少動態效果」時回 0，畫面直接到最後的樣子。
abstract class AppMotion {
  static const Curve curve = Curves.easeOutCubic;

  /// 顏色、圖示這類小變化。
  static Duration quick(BuildContext context) => _resolve(context, 150);

  /// 內容出現、進度條移動。
  static Duration normal(BuildContext context) => _resolve(context, 240);

  /// 數字累加。
  static Duration count(BuildContext context) => _resolve(context, 600);

  static Duration _resolve(BuildContext context, int milliseconds) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);
}
