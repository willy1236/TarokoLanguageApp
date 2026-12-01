// 題卡上的發音語速滾輪：垂直滑動選 0.5x～1.5x，也可用 TalkBack／VoiceOver
// 的 increase／decrease 逐格調整。選中值存在全域的 [playbackRateController]。
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../services/display_mode_controller.dart';
import '../../../services/playback_rate_controller.dart';

class QuizRateWheel extends StatefulWidget {
  const QuizRateWheel({super.key});

  @override
  State<QuizRateWheel> createState() => _QuizRateWheelState();
}

class _QuizRateWheelState extends State<QuizRateWheel> {
  static final _steps = PlaybackRateController.steps;

  late final FixedExtentScrollController _scroll = FixedExtentScrollController(
    initialItem: _indexOf(playbackRateController.rate),
  );

  @override
  void initState() {
    super.initState();
    playbackRateController.addListener(_followRate);
  }

  @override
  void dispose() {
    playbackRateController.removeListener(_followRate);
    _scroll.dispose();
    super.dispose();
  }

  static int _indexOf(double rate) =>
      _steps.indexWhere((s) => (s - rate).abs() < 0.05);

  /// 語速被滾輪以外的方式改了（Semantics 動作）時，讓滾輪轉到對應的格。
  void _followRate() {
    if (!_scroll.hasClients) return;
    final target = _indexOf(playbackRateController.rate);
    if (_scroll.selectedItem == target) return;
    _scroll.animateToItem(
      target,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
    );
  }

  void _nudge(int delta) =>
      playbackRateController.setRate(playbackRateController.rate + delta * 0.1);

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
        final label = context.modeText('語速', kids: '說話快慢');
        final height = senior ? 64.0 : 56.0;
        final itemExtent = senior ? 34.0 : 28.0;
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
            height: height,
            padding: const EdgeInsets.only(left: 12, right: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.gold, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppTypography.serif(
                    fontSize: AppTypography.size(
                      AppTypography.caption,
                      seniorMode: senior,
                    ),
                    fontWeight: FontWeight.w600,
                    color: AppColors.gold,
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(
                  width: senior ? 72 : 60,
                  child: ListWheelScrollView.useDelegate(
                    controller: _scroll,
                    itemExtent: itemExtent,
                    physics: const FixedExtentScrollPhysics(),
                    diameterRatio: 1.8,
                    perspective: 0.004,
                    overAndUnderCenterOpacity: 0.35,
                    onSelectedItemChanged: (i) =>
                        playbackRateController.setRate(_steps[i]),
                    childDelegate: ListWheelChildListDelegate(
                      children: [
                        for (final step in _steps)
                          Center(
                            child: Text(
                              '${step.toStringAsFixed(1)}x',
                              style: AppTypography.serif(
                                fontSize: AppTypography.size(
                                  AppTypography.bodyLarge,
                                  seniorMode: senior,
                                ),
                                fontWeight: FontWeight.w700,
                                color: AppColors.creamLight,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
