import 'package:flutter/material.dart';

import '../../core/constants/app_motion.dart';

/// 切換時新舊兩頁交疊淡換的 [IndexedStack]；沒顯示的頁面一樣保留狀態。
///
/// 只有疊在上層的那頁變透明（往後切是新頁淡入，往前切是舊頁淡出），下層全程不透明，
/// 所以深色與淺色頁互切時不會露出底色閃一下。
class CrossFadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;

  const CrossFadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  @override
  State<CrossFadeIndexedStack> createState() => _CrossFadeIndexedStackState();
}

class _CrossFadeIndexedStackState extends State<CrossFadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, value: 1)..addStatusListener((status) {
        // 淡換結束，收起舊頁。
        if (status.isCompleted) setState(() => _previous = null);
      });

  /// 正在被換掉的那頁；沒有在切換時是 null。
  int? _previous;

  @override
  void didUpdateWidget(CrossFadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final duration = AppMotion.quick(context);
    if (duration == Duration.zero) {
      _previous = null;
      _controller.value = 1;
      return;
    }
    _previous = old.index;
    _controller
      ..duration = duration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Animation<double> _opacityOf(int i) {
    final previous = _previous;
    if (previous == null) return kAlwaysCompleteAnimation;
    if (i == widget.index && i > previous) return _controller;
    if (i == previous && i > widget.index) return ReverseAnimation(_controller);
    return kAlwaysCompleteAnimation;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (i, child) in widget.children.indexed)
        Offstage(
          offstage: i != widget.index && i != _previous,
          child: IgnorePointer(
            ignoring: i != widget.index,
            child: ExcludeFocus(
              excluding: i != widget.index,
              child: FadeTransition(opacity: _opacityOf(i), child: child),
            ),
          ),
        ),
    ],
  );
}
