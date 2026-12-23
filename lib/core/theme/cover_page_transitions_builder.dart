import 'package:flutter/material.dart';

/// Android 換頁：新頁淡入蓋上去，舊頁留在原地不動。
///
/// 系統預設會先把舊頁淡掉，新頁還沒顯示完，中間會露出主題的米白底色，進出深色頁
/// （影片、文章）時就閃一下。返回手勢的預覽沿用系統效果。
class CoverPageTransitionsBuilder extends PredictiveBackPageTransitionsBuilder {
  const CoverPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => super.buildTransitions(
    route,
    context,
    animation,
    // 這一頁被別頁蓋住或重新露出時的動畫，一律不播。
    kAlwaysDismissedAnimation,
    child,
  );
}
