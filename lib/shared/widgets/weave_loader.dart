// 載入動畫：一小塊太魯閣織紋，菱形由左到右一格格織出來，再依序淡掉。

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class WeaveLoader extends StatefulWidget {
  final Color color;

  const WeaveLoader({super.key, this.color = AppColors.primary});

  @override
  State<WeaveLoader> createState() => _WeaveLoaderState();
}

class _WeaveLoaderState extends State<WeaveLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 減少動態效果時停在織好的樣子。
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '載入中',
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size(88, 24),
        painter: _WeavePainter(_controller, widget.color),
      ),
    ),
  );
}

class _WeavePainter extends CustomPainter {
  static const _count = 4;

  /// 相鄰兩格差多少進度，以及每格織完所需的進度。
  static const _stagger = 0.08;
  static const _draw = 0.24;

  /// 從這個進度開始依序淡掉。
  static const _fadeStart = 0.62;

  final Animation<double> progress;
  final Color color;

  _WeavePainter(this.progress, this.color) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _count;
    for (var i = 0; i < _count; i++) {
      final delay = i * _stagger;
      final drawn = Curves.easeInOut.transform(
        ((progress.value - delay) / _draw).clamp(0.0, 1.0),
      );
      final faded = ((progress.value - _fadeStart - delay) / 0.14).clamp(
        0.0,
        1.0,
      );
      if (drawn == 0 || faded == 1) continue;
      final paint = Paint()
        ..color = color.withValues(alpha: color.a * (1 - faded))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final center = Offset(cell * (i + 0.5), size.height / 2);
      final radius = math.min(cell, size.height) / 2 - 1;
      _drawDiamond(canvas, center, radius, drawn, paint);
      _drawDiamond(canvas, center, radius * 0.45, drawn, paint);
    }
  }

  void _drawDiamond(
    Canvas canvas,
    Offset center,
    double radius,
    double drawn,
    Paint paint,
  ) {
    final path = Path()
      ..moveTo(center.dx - radius, center.dy)
      ..lineTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..close();
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * drawn), paint);
  }

  @override
  bool shouldRepaint(_WeavePainter old) => old.color != color;
}
