import 'package:flutter/material.dart';

import '../../core/constants/app_motion.dart';

/// 會累加的數字：[value] 變動時從舊值跑到新值。
///
/// 還沒載入（null）時顯示 0，載入完直接顯示結果；要從頭跑就給 [from]。
class AnimatedCount extends StatelessWidget {
  final int? value;

  /// 第一次顯示時的起點。
  final int? from;

  /// 接在數字後面的文字，例如「 / 10」。
  final String suffix;
  final TextStyle? style;

  const AnimatedCount({
    super.key,
    required this.value,
    this.from,
    this.suffix = '',
    this.style,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<int>(
    key: ValueKey(value == null),
    tween: IntTween(begin: from, end: value ?? 0),
    duration: AppMotion.count(context),
    curve: AppMotion.curve,
    builder: (_, shown, _) => Text('$shown$suffix', style: style),
  );
}
