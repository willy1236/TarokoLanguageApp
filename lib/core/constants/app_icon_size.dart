import 'package:flutter/widgets.dart';

/// 圖示尺寸 tokens — 實機回報預設 20~24 太小、不好按且容易誤觸鄰近按鈕，
/// 統一由此放大，並以 [tapTarget] 保證觸控熱區。
abstract class AppIconSize {
  /// 標題列／工具列上的可點圖示（IconButton 為主）。
  static double action(bool seniorMode) => seniorMode ? 34 : 28;

  /// 卡片或列內的可點小圖示。
  static double inline(bool seniorMode) => seniorMode ? 30 : 22;

  /// 列尾的指示箭頭等次要圖示。
  static double chevron(bool seniorMode) => seniorMode ? 26 : 20;

  /// 最小觸控熱區（Material a11y 建議 48dp）。
  static const double tapTarget = 48;

  /// 依裝置大小的觸控熱區：手機 [tapTarget]，平板等大螢幕放大到 64。
  static double tapTargetOf(BuildContext context) =>
      isLargeScreen(context) ? 64 : tapTarget;

  /// 大螢幕 AppBar 的返回鍵欄寬。高度受工具列限制，改由寬度補足熱區。
  static const double largeScreenLeadingWidth = 80;

  /// 短邊 600dp 以上算大螢幕；看短邊，手機橫放才不會被當成平板。
  static bool isLargeScreen(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= 600;
}
