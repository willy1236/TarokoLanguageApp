// 題卡上的發音語速刻度轉盤：11 個刻度（0.5x～1.5x）橫向排開，金色指針固定在中間，
// 左右滑動讓刻度移動、放開吸附到最近的 0.1 格點，也可直接點刻度，或用
// TalkBack／VoiceOver 的 increase／decrease 逐格調整。選中值存在全域的
// [playbackRateController]。往左滑＝較大的刻度來到指針下＝加快。
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../services/display_mode_controller.dart';
import '../../../services/playback_rate_controller.dart';

class QuizRateDial extends StatefulWidget {
  const QuizRateDial({super.key});

  @override
  State<QuizRateDial> createState() => _QuizRateDialState();
}

class _QuizRateDialState extends State<QuizRateDial>
    with SingleTickerProviderStateMixin {
  static final _steps = PlaybackRateController.steps;
  static final _lastIndex = _steps.length - 1;

  /// 刻度列的位置，單位是「格」：整數就是剛好對齊某個刻度。
  late double _pos = _indexOf(playbackRateController.rate).toDouble();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    playbackRateController.addListener(_followRate);
    _anim.addListener(
      () => setState(
        () => _pos =
            _from + (_target - _from) * Curves.easeOut.transform(_anim.value),
      ),
    );
  }

  @override
  void dispose() {
    playbackRateController.removeListener(_followRate);
    _anim.dispose();
    super.dispose();
  }

  static int _indexOf(double rate) =>
      _steps.indexWhere((s) => (s - rate).abs() < 0.05);

  double _from = 0;
  double _target = 0;

  void _animateTo(double target) {
    _from = _pos;
    _target = target;
    _anim.forward(from: 0);
  }

  /// 語速被轉盤以外的方式改了（點刻度、Semantics 動作）時，讓刻度列移到對應的格。
  void _followRate() {
    if (_dragging) return;
    final target = _indexOf(playbackRateController.rate);
    if ((_pos - target).abs() < 0.01) return;
    _animateTo(target.toDouble());
  }

  void _select(int index) => playbackRateController.setRate(_steps[index]);

  void _nudge(int delta) =>
      playbackRateController.setRate(playbackRateController.rate + delta * 0.1);

  void _onDragStart(DragStartDetails _) {
    _dragging = true;
    _anim.stop();
  }

  void _onDragUpdate(DragUpdateDetails details, double spacing) {
    setState(() {
      _pos = (_pos - details.delta.dx / spacing).clamp(
        0.0,
        _lastIndex.toDouble(),
      );
    });
    _select(_pos.round());
  }

  void _onDragEnd([DragEndDetails? _]) {
    _dragging = false;
    final target = _pos.round();
    _select(target);
    _animateTo(target.toDouble());
  }

  /// 讀屏念的目前值，例如「目前 1.0 倍」。
  static String _said(double rate) => '目前 ${rate.toStringAsFixed(1)} 倍';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        playbackRateController,
        displayModeController,
      ]),
      builder: (context, _) {
        final senior = displayModeController.isSenior;
        final rate = playbackRateController.rate;
        final canIncrease = rate < PlaybackRateController.max - 0.05;
        final canDecrease = rate > PlaybackRateController.min + 0.05;
        final spacing = senior ? 40.0 : 32.0;
        final label = context.modeText('語速', kids: '說話快慢');
        final captionStyle = AppTypography.serif(
          fontSize: AppTypography.size(
            AppTypography.caption,
            seniorMode: senior,
          ),
          fontWeight: FontWeight.w600,
          color: AppColors.gold,
          letterSpacing: 0.5,
        );
        final hintStyle = AppTypography.sans(
          fontSize: AppTypography.size(
            AppTypography.caption,
            seniorMode: senior,
          ),
          color: AppColors.creamLight.withValues(alpha: 0.7),
        );
        return Semantics(
          container: true,
          excludeSemantics: true,
          label: context.modeText('調整語速', kids: '調整說話快慢'),
          value: _said(rate),
          // 平台在 increase／decrease 時會直接念 increasedValue／decreasedValue，
          // 到邊界就不提供該方向，報讀器也不會說還能調。
          increasedValue: canIncrease ? _said(rate + 0.1) : null,
          decreasedValue: canDecrease ? _said(rate - 0.1) : null,
          onIncrease: canIncrease ? () => _nudge(1) : null,
          onDecrease: canDecrease ? () => _nudge(-1) : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            decoration: BoxDecoration(
              color: AppColors.creamLight.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(label, style: captionStyle),
                    const Spacer(),
                    Text(
                      '${rate.toStringAsFixed(1)}x',
                      style: AppTypography.serif(
                        fontSize: AppTypography.size(
                          AppTypography.bodyLarge,
                          seniorMode: senior,
                        ),
                        fontWeight: FontWeight.w700,
                        color: AppColors.gold,
                      ),
                    ),
                  ],
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        final offset = (details.localPosition.dx - width / 2);
                        _select(
                          (_pos + offset / spacing).round().clamp(
                            0,
                            _lastIndex,
                          ),
                        );
                      },
                      onHorizontalDragStart: _onDragStart,
                      onHorizontalDragUpdate: (d) => _onDragUpdate(d, spacing),
                      onHorizontalDragEnd: _onDragEnd,
                      onHorizontalDragCancel: _onDragEnd,
                      child: SizedBox(
                        height: senior ? 56 : 44,
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _DialPainter(pos: _pos, spacing: spacing),
                        ),
                      ),
                    );
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('慢', style: hintStyle),
                    Text('快', style: hintStyle),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 畫刻度與中間的金色指針。離指針越遠的刻度越淡；0.5、1.0、1.5 的刻度較長。
class _DialPainter extends CustomPainter {
  final double pos;
  final double spacing;

  const _DialPainter({required this.pos, required this.spacing});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final midY = size.height / 2;
    final reach = size.width / 2;
    final tick = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i <= PlaybackRateController.steps.length - 1; i++) {
      final x = centerX + (i - pos) * spacing;
      if (x < -2 || x > size.width + 2) continue;
      final fade = (1 - ((x - centerX).abs() / reach)).clamp(0.0, 1.0);
      tick.color = AppColors.creamLight.withValues(alpha: 0.12 + 0.7 * fade);
      final major = i % 5 == 0;
      final half = (major ? 0.36 : 0.22) * size.height;
      canvas.drawLine(Offset(x, midY - half), Offset(x, midY + half), tick);
    }
    final pointer = Paint()
      ..color = AppColors.gold
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX, 2),
      Offset(centerX, size.height - 2),
      pointer,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.pos != pos || old.spacing != spacing;
}
