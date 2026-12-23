// 四支測驗畫面共用的版面：進度條、單元標籤、深色題卡（題幹＋播放鍵與語速小按鈕）、
// 選項、下一題按鈕與錯誤畫面。畫面差異只剩標籤文字、題卡說明與錯誤文案，
// 由 [QuizFlowView] 的參數帶入。

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_motion.dart';
import '../../../core/utils/audio_url.dart';
import '../../../services/display_mode_controller.dart';
import '../../../services/playback_rate_controller.dart';
import '../../../shared/widgets/async_state_view.dart';
import '../../../shared/widgets/truku_painters.dart';
import '../../../shared/widgets/truku_widgets.dart';
import 'quiz_flow_controller.dart';
import 'quiz_rate_dial.dart';
import '../../../shared/widgets/fade_in.dart';
import '../../../core/constants/app_typography.dart';

/// 題目發音播放。失敗時呼叫 [onError]（畫面顯示 SnackBar）。
class QuizAudio {
  final _player = AudioPlayer();

  Future<void> play(
    String? url, {
    double rate = 1.0,
    required VoidCallback onError,
  }) async {
    if (url == null) return;
    try {
      await _player.stop();
      await _player.setPlaybackRate(rate);
      await _player.play(UrlSource(sanitizeAudioUrl(url)));
    } catch (e) {
      debugPrint('QuizAudio.play failed: $e');
      onError();
    }
  }

  void dispose() => _player.dispose();
}

class QuizFlowView extends StatelessWidget {
  final QuizFlowController controller;
  final QuizAudio audio;

  /// 題卡上方的小字（例如「LEVEL · A1」）與大字標題。
  final String unitCaption;
  final String unitTitle;
  final double unitTitleSize;

  /// 題卡左上的說明（例如「聆聽 · 選出正確答案」），可依目前這題決定。
  final String Function(BuildContext context, QuizFlowQuestion question)
  cardCaption;

  final Future<void> Function() onRetry;
  final Future<void> Function() onConfirm;

  /// 自訂錯誤文案；回 null 走 [TrukuErrorView] 預設規則。
  final String? Function(Object? error)? errorMessageOf;

  /// 錯誤是否可重試（例如已完成分級測驗就不給重試）。
  final bool Function(Object? error)? retryable;

  /// 錯誤時整頁換成自訂畫面（例如已做過分級測驗）；回 null 走預設錯誤畫面。
  final Widget? Function(BuildContext context, Object? error)? errorBuilder;

  /// phase 為 done 時的畫面；null 則維持轉圈（送出後由畫面導頁）。
  final WidgetBuilder? doneBuilder;

  const QuizFlowView({
    super.key,
    required this.controller,
    required this.audio,
    required this.unitCaption,
    required this.unitTitle,
    this.unitTitleSize = 18,
    required this.cardCaption,
    required this.onRetry,
    required this.onConfirm,
    this.errorMessageOf,
    this.retryable,
    this.errorBuilder,
    this.doneBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            switch (controller.phase) {
              case QuizFlowPhase.loading:
                return const TrukuLoadingView();
              case QuizFlowPhase.error:
                return _buildError(context);
              case QuizFlowPhase.done:
                return doneBuilder?.call(context) ?? const TrukuLoadingView();
              case QuizFlowPhase.quiz:
                return _buildQuiz(context);
            }
          },
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    final error = controller.error;
    final custom = errorBuilder?.call(context, error);
    if (custom != null) return custom;
    final canRetry = retryable?.call(error) ?? true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: _BackArrow(onTap: () => Navigator.pop(context)),
        ),
        Expanded(
          child: TrukuErrorView(
            error: error,
            message: errorMessageOf?.call(error),
            onRetry: canRetry ? onRetry : null,
            kidsCopy: context.isKidsMode,
          ),
        ),
      ],
    );
  }

  Widget _buildQuiz(BuildContext context) {
    final question = controller.current;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProgressBar(index: controller.currentIndex, total: controller.total),
          QuizUnitLabel(
            caption: unitCaption,
            title: unitTitle,
            titleSize: unitTitleSize,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            // 換題淡入；選項也跟著重建，上一題的選取顏色不會帶過來。
            child: FadeIn(
              key: ValueKey(controller.currentIndex),
              child: Column(
                children: [
                  _QuestionCard(
                    caption: cardCaption(context, question),
                    question: question,
                    onPlay: () => audio.play(
                      question.audioUrl,
                      rate: playbackRateController.rate,
                      onError: () {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              pickModeText(
                                '發音播放失敗，請稍後再試',
                                kids: '聲音放不出來，等一下再試試',
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final option in question.options) ...[
                    _OptionTile(
                      label: option.text,
                      selected: option.id == controller.selectedOptionId,
                      onTap: () => controller.select(option.id),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      QuizBottomButton(
                        label: controller.isLast
                            ? context.modeText('完成測驗 →', kids: '做完了 →')
                            : '下一題 →',
                        primary: true,
                        onTap: controller.selectedOptionId == null
                            ? null
                            : onConfirm,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackArrow extends StatelessWidget {
  final VoidCallback onTap;

  const _BackArrow({required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: const CustomPaint(size: Size(24, 24), painter: BackArrowPainter()),
  );
}

class _ProgressBar extends StatelessWidget {
  final int index;
  final int total;

  const _ProgressBar({required this.index, required this.total});

  @override
  Widget build(BuildContext context) {
    final widthFactor = total == 0 ? 0.0 : (index + 1) / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          _BackArrow(onTap: () => Navigator.pop(context)),
          const SizedBox(width: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Container(
                height: 6,
                color: AppColors.creamDeep,
                child: AnimatedFractionallySizedBox(
                  duration: AppMotion.normal(context),
                  curve: AppMotion.curve,
                  alignment: Alignment.centerLeft,
                  widthFactor: widthFactor,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.primary, AppColors.gold],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${index + 1} / $total',
            style: AppTypography.mono(
              fontSize: AppTypography.caption,
              color: AppColors.inkMuted,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class QuizUnitLabel extends StatelessWidget {
  final String caption;
  final String title;
  final double titleSize;

  const QuizUnitLabel({
    super.key,
    required this.caption,
    required this.title,
    this.titleSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: AppTypography.latin(
              fontSize: AppTypography.caption,
              fontStyle: FontStyle.italic,
              color: AppColors.inkMuted,
              letterSpacing: 2.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: AppTypography.serif(
              fontSize: titleSize,
              fontWeight: FontWeight.w500,
              color: AppColors.inkSoft,
              letterSpacing: 0.9,
            ),
          ),
        ],
      ),
    );
  }
}

/// 深色題卡：有插圖放在題幹上方；有題幹就顯示題幹，聽力題（無題幹）留同高度空白；
/// 有音檔才顯示播放鍵與語速小按鈕。
class _QuestionCard extends StatelessWidget {
  final String caption;
  final QuizFlowQuestion question;
  final VoidCallback onPlay;

  const _QuestionCard({
    required this.caption,
    required this.question,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final prompt = question.prompt;
    final imageUrl = question.imageUrl;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.1,
              child: CustomPaint(
                painter: TrukuWeavePainter(
                  color: AppColors.gold,
                  opacity: 1.0,
                  scale: 0.8,
                ),
              ),
            ),
          ),
          Positioned(
            top: 18,
            right: 18,
            child: Opacity(
              opacity: 0.6,
              child: TrukuDiamond(
                size: 26,
                color: AppColors.gold,
                strokeWidth: 1.2,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 右側讓出右上角菱形裝飾的位置。
                Padding(
                  padding: const EdgeInsets.only(right: 28),
                  child: Text(
                    caption,
                    style: AppTypography.sans(
                      fontSize: AppTypography.caption,
                      color: AppColors.gold,
                      letterSpacing: 2.2,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (imageUrl != null) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: Image.network(
                      imageUrl,
                      width: double.infinity,
                      fit: BoxFit.contain,
                      frameBuilder: fadeInImageFrame,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (prompt == null)
                  const SizedBox(height: 76)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 140),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          prompt,
                          style: AppTypography.latin(
                            fontSize: question.isSentence
                                ? AppTypography.headline
                                : AppTypography.display44,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w500,
                            color: AppColors.creamLight,
                            letterSpacing: question.isSentence ? 0.5 : 1.12,
                            height: question.isSentence ? 1.35 : 1.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (question.audioUrl != null) ...[
                  if (prompt != null) const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: _PlayButton(onTap: onPlay)),
                      const SizedBox(width: 10),
                      const QuizRateButton(),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  final VoidCallback onTap;

  const _PlayButton({required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 56,
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CustomPaint(
            size: const Size(20, 20),
            painter: SpeakerIconPainter(color: AppColors.ink),
          ),
          const SizedBox(width: 10),
          // 系統字級放大、螢幕又窄時，文字會放不下，這時縮小而不溢出。
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                context.modeText('播放發音', kids: '聽發音'),
                style: AppTypography.serif(
                  fontSize: AppTypography.bodyLarge,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 測驗畫面底部的主要／次要按鈕（需放在 Row 內，會自動 Expanded）。
class QuizBottomButton extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback? onTap;

  const QuizBottomButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = primary && onTap == null;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.quick(context),
          height: 50,
          decoration: BoxDecoration(
            color: primary
                ? (disabled ? AppColors.creamDeep : AppColors.primary)
                : AppColors.creamLight,
            borderRadius: BorderRadius.circular(12),
            border: primary
                ? null
                : Border.all(color: AppColors.creamDeep, width: 1.5),
          ),
          child: Center(
            child: Text(
              label,
              style: AppTypography.serif(
                fontSize: AppTypography.body,
                fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                color: primary
                    ? (disabled ? AppColors.fog : AppColors.creamLight)
                    : AppColors.inkSoft,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.quick(context),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.cream : AppColors.creamLight,
          borderRadius: BorderRadius.circular(14),
          border: Border(
            left: BorderSide(
              color: selected ? AppColors.primary : AppColors.creamDeep,
              width: 3,
            ),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.latin(
            fontSize: AppTypography.subtitle,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}
