// 測驗紀錄詳解共用的逐題卡片，供 quiz / listening 詳解畫面共用。
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/audio_url.dart';
import '../../models/history_models.dart';
import '../../services/display_mode_controller.dart';
import '../../services/guest_mode_controller.dart';
import '../../services/history_service.dart';
import '../../shared/widgets/report_sheet.dart';
import '../../shared/widgets/animated_count.dart';
import '../../core/constants/app_typography.dart';

/// 閱讀與聽力詳解共用的 [ReviewCard] 詳解區文字，單字與句子兩種格式。
/// [wordSubtitle] 只用在單字題：閱讀放英文，聽力沒有副標。
({String title, String? subtitle, String? explanation}) reviewDetailText(
  QuizItemDetail detail, {
  required bool isSentence,
  required String? wordSubtitle,
}) => isSentence
    ? (title: detail.truku, subtitle: detail.zh, explanation: detail.context)
    : (
        title: '${detail.truku} · ${detail.zh}',
        subtitle: wordSubtitle,
        explanation: detail.explanation,
      );

class ReviewCard extends StatelessWidget {
  final int order;
  final String? promptText;
  final String? promptAudioUrl;
  final bool isCorrect;
  final String yourAnswerText;
  final String correctAnswerText;
  final String detailTitle;
  final String? detailSubtitle;
  final String? explanation;
  final String? detailAudioUrl;

  /// 詳解區上方的插圖，載入失敗就不顯示。
  final String? imageUrl;
  final AudioPlayer player;
  final String sessionId;
  final String questionId;
  final String questionType;

  const ReviewCard({
    super.key,
    required this.order,
    required this.promptText,
    required this.promptAudioUrl,
    required this.isCorrect,
    required this.yourAnswerText,
    required this.correctAnswerText,
    required this.detailTitle,
    required this.detailSubtitle,
    required this.explanation,
    required this.detailAudioUrl,
    this.imageUrl,
    required this.player,
    required this.sessionId,
    required this.questionId,
    required this.questionType,
  });

  Future<void> _report(BuildContext context) => showReportSheet(
    context,
    title: pickModeText('回報問題', kids: '這題怪怪的'),
    description: pickModeText('請說明題目或答案哪裡有誤，我們會再確認。', kids: '哪裡怪怪的？告訴我們'),
    hintText: pickModeText('例如：正確答案有誤、發音與題目不符', kids: '例如：答案不對、聲音跟題目不一樣'),
    submitLabel: pickModeText('送出回報', kids: '送出'),
    successMessage: pickModeText('已送出回報，感謝您的協助', kids: '謝謝你告訴我們！'),
    maxLength: 1000,
    onSubmit: (message) => HistoryService.reportQuestion(
      questionType: questionType,
      sessionId: sessionId,
      questionId: questionId,
      message: message,
    ),
    errorMessage: (e) => e is ApiException
        ? (e.isQuestionNotFound
              ? pickModeText('找不到此題目，可能資料已異動', kids: '找不到這一題')
              : e.message)
        : pickModeText('回報失敗，請稍後再試', kids: '沒有送出去，等一下再試試'),
  );

  /// 兩顆播放鍵播的是同一個音檔（目前單字與聽力都是）時只留題目列那顆，
  /// 免得使用者以為是兩段不同的錄音。
  bool get _singleAudio =>
      promptAudioUrl != null && promptAudioUrl == detailAudioUrl;

  Future<void> _play(BuildContext context, String? url) async {
    if (url == null) return;
    try {
      await player.stop();
      await player.play(UrlSource(sanitizeAudioUrl(url)));
    } catch (e) {
      debugPrint('HistoryReviewCard._play failed: $e');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pickModeText('發音播放失敗，請稍後再試', kids: '聲音放不出來，等一下再試試')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          left: BorderSide(
            color: isCorrect ? AppColors.moss : AppColors.danger,
            width: 4,
          ),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '第 $order 題',
                style: AppTypography.mono(
                  fontSize: AppTypography.caption,
                  color: AppColors.inkMuted,
                  letterSpacing: 1.0,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: (isCorrect ? AppColors.moss : AppColors.danger)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isCorrect
                      ? context.modeText('答對', kids: '答對了')
                      : context.modeText('答錯', kids: '答錯了'),
                  style: TextStyle(
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w600,
                    color: isCorrect ? AppColors.moss : AppColors.danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (promptText != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    promptText!,
                    style: AppTypography.serif(
                      fontSize: AppTypography.subtitle,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (promptAudioUrl != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _promptAudioButton(context),
                  ),
              ],
            ),
          if (promptText != null) const SizedBox(height: 12),
          // 沒有題幹時發音按鈕放在作答區右側，不獨佔一列。
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _answerRow(
                      context.modeText('你的作答', kids: '你選的'),
                      yourAnswerText,
                      isCorrect ? AppColors.moss : AppColors.danger,
                    ),
                    if (!isCorrect) ...[
                      const SizedBox(height: 6),
                      _answerRow('正確答案', correctAnswerText, AppColors.moss),
                    ],
                  ],
                ),
              ),
              if (promptText == null && promptAudioUrl != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _promptAudioButton(context),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.creamDeep),
          const SizedBox(height: 12),
          if (imageUrl != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 120),
              child: Image.network(
                imageUrl!,
                width: double.infinity,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detailTitle,
                      style: AppTypography.latin(
                        fontSize: AppTypography.bodyLarge,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                    if (detailSubtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        detailSubtitle!,
                        style: const TextStyle(
                          fontSize: AppTypography.body,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                    if (explanation != null && explanation!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        explanation!,
                        style: const TextStyle(
                          fontSize: AppTypography.caption,
                          color: AppColors.inkMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (detailAudioUrl != null && !_singleAudio)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () => _play(context, detailAudioUrl),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: const Icon(
                            Icons.play_arrow,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.modeText('標準發音', kids: '正確的念法'),
                        style: const TextStyle(
                          fontSize: AppTypography.caption,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (!guestModeController.isGuest) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _report(context),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(
                  Icons.flag_outlined,
                  size: 14,
                  color: AppColors.inkMuted,
                ),
                label: Text(
                  context.modeText('回報問題', kids: '這題怪怪的'),
                  style: const TextStyle(
                    fontSize: AppTypography.caption,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _promptAudioButton(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: () => _play(context, promptAudioUrl),
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.gold,
            ),
            child: const Icon(Icons.volume_up, size: 18, color: AppColors.ink),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _singleAudio ? '發音' : context.modeText('原題發音', kids: '題目的聲音'),
          style: TextStyle(
            fontSize: AppTypography.caption,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _answerRow(String label, String value, Color valueColor) {
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: AppTypography.caption,
              color: AppColors.inkMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

class ScoreHeader extends StatelessWidget {
  final String title;
  final int score;
  final int total;

  /// 分數下方的選填區塊（例如分級測驗的建議等級與說明句），自帶樣式。
  final Widget? footer;

  /// 精簡模式時標題字級 +2；分數是展示字級，不隨模式變動。
  final bool seniorMode;

  /// 標題上方的返回鍵，各詳解畫面都用 `AppBackButton(onDark: true)`。
  final Widget? leading;

  /// 剛交卷的結算頁傳 true，分數從 0 累加；回看紀錄直接顯示。
  final bool justFinished;

  const ScoreHeader({
    super.key,
    required this.title,
    required this.score,
    required this.total,
    this.footer,
    this.seniorMode = false,
    this.leading,
    this.justFinished = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null)
            // 觸控區比箭頭大，左邊距扣掉內縮量，讓箭頭與標題左緣對齊。
            // 不用 Transform 平移：移出父層範圍的部分會點不到。
            Padding(
              padding: EdgeInsets.only(
                left: 36 - AppIconSize.tapTargetOf(context) / 2,
                top: 4,
              ),
              child: leading!,
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, leading == null ? 28 : 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.latin(
                    fontSize: AppTypography.size(
                      AppTypography.caption,
                      seniorMode: seniorMode,
                    ),
                    fontStyle: FontStyle.italic,
                    color: AppColors.gold,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedCount(
                  value: score,
                  from: justFinished ? 0 : null,
                  suffix: ' / $total',
                  style: AppTypography.serif(
                    fontSize: AppTypography.display36,
                    fontWeight: FontWeight.w700,
                    color: AppColors.creamLight,
                  ),
                ),
                if (footer != null) ...[const SizedBox(height: 16), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
