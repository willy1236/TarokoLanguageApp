// 內容出現時淡入，取代直接跳出來。

import 'package:flutter/material.dart';

import '../../core/constants/app_motion.dart';

/// [child] 第一次出現時淡入一次，之後重建不再播；要重播就換 key。
class FadeIn extends StatelessWidget {
  final Widget child;

  /// 前段先保持透明，很快就會換掉的內容（例如轉圈）不會閃一下。
  final bool delayed;

  const FadeIn({super.key, required this.child, this.delayed = false});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: AppMotion.normal(context) * (delayed ? 2 : 1),
    curve: delayed
        ? const Interval(0.4, 1, curve: AppMotion.curve)
        : AppMotion.curve,
    builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
    child: child,
  );
}

/// 給 `Image.network` 的 `frameBuilder`：圖片下載完才淡入，已在快取裡的直接顯示。
Widget fadeInImageFrame(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) => wasSynchronouslyLoaded
    ? child
    : AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: AppMotion.normal(context),
        curve: AppMotion.curve,
        child: child,
      );
