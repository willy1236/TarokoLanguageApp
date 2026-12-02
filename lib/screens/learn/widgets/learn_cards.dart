// 學習首頁的卡片元件：單字／聽力測驗入口、分級測驗摘要與入口、分級測驗選項。

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/widgets/truku_painters.dart';
import '../../../shared/widgets/truku_widgets.dart';
import '../../../core/constants/app_typography.dart';
import '../../../services/display_mode_controller.dart';
import '../../../shared/widgets/pressable.dart';

class LearnPlacementOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool done;
  final VoidCallback onTap;

  const LearnPlacementOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.done = false,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.creamDeep, width: 1),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 24),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleStyle(color: AppColors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    done ? context.modeText('已完成', kids: '完成了') : subtitle,
                    style: AppTypography.bodyStyle(color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
            const TrukuChevron(color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}

// ── VocabQuizCard ─────────────────────────────────────────────────────────────

class LearnVocabQuizCard extends StatelessWidget {
  final VoidCallback onTap;

  const LearnVocabQuizCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Opacity(
                    opacity: 0.15,
                    child: CustomPaint(
                      painter: TrukuWeavePainter(
                        color: AppColors.gold,
                        opacity: 1.0,
                        scale: 0.7,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: TrukuDiamond(
                  size: 40,
                  color: AppColors.gold.withValues(alpha: 0.4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.modeText(
                        'SLHAYAN · 單字測驗',
                        kids: 'SLHAYAN · 單字練習',
                      ),
                      style: AppTypography.latin(
                        fontSize: AppTypography.caption,
                        fontStyle: FontStyle.italic,
                        color: AppColors.gold,
                        letterSpacing: 2.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.modeText('單字測驗', kids: '單字練習'),
                      style: AppTypography.serif(
                        fontSize: AppTypography.headline,
                        fontWeight: FontWeight.w600,
                        color: AppColors.creamLight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.modeText(
                        '選級別，測驗詞彙\n單字卡跟讀．答題挑戰',
                        kids: '選一個關卡\n看單字卡、跟著念、來答題',
                      ),
                      style: AppTypography.sans(
                        fontSize: AppTypography.body,
                        height: 1.5,
                        color: AppColors.mist,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── ListeningQuizCard ─────────────────────────────────────────────────────────

class LearnListeningQuizCard extends StatelessWidget {
  final VoidCallback onTap;

  const LearnListeningQuizCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AppColors.mossDeep,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Opacity(
                    opacity: 0.15,
                    child: CustomPaint(
                      painter: TrukuWeavePainter(
                        color: AppColors.gold,
                        opacity: 1.0,
                        scale: 0.7,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: TrukuDiamond(
                  size: 40,
                  color: AppColors.gold.withValues(alpha: 0.4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.modeText('ENDAAN · 聽力測驗', kids: 'ENDAAN · 聽力練習'),
                      style: AppTypography.latin(
                        fontSize: AppTypography.caption,
                        fontStyle: FontStyle.italic,
                        color: AppColors.gold,
                        letterSpacing: 2.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.modeText('聽力測驗', kids: '聽力練習'),
                      style: AppTypography.serif(
                        fontSize: AppTypography.headline,
                        fontWeight: FontWeight.w600,
                        color: AppColors.creamLight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.modeText(
                        '聽發音，選出正確答案\n練耳朵．練反應',
                        kids: '聽一聽，選一選\n考考你的耳朵',
                      ),
                      style: AppTypography.sans(
                        fontSize: AppTypography.body,
                        height: 1.5,
                        color: AppColors.mist,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── PlacementSummaryCard ──────────────────────────────────────────────────────

class LearnPlacementSummaryCard extends StatelessWidget {
  final String? quizLevel;
  final String? listeningLevel;
  final VoidCallback onTap;

  const LearnPlacementSummaryCard({
    super.key,
    required this.quizLevel,
    required this.listeningLevel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final none = context.modeText('尚未測驗', kids: '還沒玩過');
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.creamDeep, width: 1),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const TrukuDiamond(
              size: 28,
              color: AppColors.primary,
              filled: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.modeText('你的推薦起始等級', kids: '建議你從這關開始'),
                    style: AppTypography.serif(
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '單字 ${quizLevel ?? none}．聽力 ${listeningLevel ?? none}',
                    style: AppTypography.bodyStyle(color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
            const TrukuChevron(color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}

// ── PlacementQuizCard ─────────────────────────────────────────────────────────

class LearnPlacementQuizCard extends StatelessWidget {
  final VoidCallback onTap;

  const LearnPlacementQuizCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.creamDeep, width: 1),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 16,
            right: 16,
            child: TrukuDiamond(
              size: 40,
              color: AppColors.primary.withValues(alpha: 0.15),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.modeText('SMRMUN · 分級測驗', kids: 'SMRMUN · 找出你的關卡'),
                  style: AppTypography.latin(
                    fontSize: AppTypography.caption,
                    fontStyle: FontStyle.italic,
                    color: AppColors.primary,
                    letterSpacing: 2.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.modeText('分級測驗', kids: '找出你的關卡'),
                  style: AppTypography.serif(
                    fontSize: AppTypography.headline,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.modeText(
                    '先做一次測驗，找到最適合你的起始等級',
                    kids: '先玩一次，看看你該從哪一關開始',
                  ),
                  style: AppTypography.sans(
                    fontSize: AppTypography.body,
                    height: 1.5,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 18),
                _PillButton(
                  icon: Icons.edit_note,
                  label: context.modeText('開始測驗', kids: '開始'),
                  background: AppColors.primary,
                  foreground: AppColors.creamLight,
                  onTap: onTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _PillButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: foreground, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTypography.serif(
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: foreground,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── QuizEntryCard ─────────────────────────────────────────────────────────────

enum LearnCardTone { dark, primary }

class LearnQuizEntryCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final LearnCardTone tone;

  const LearnQuizEntryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.tone = LearnCardTone.dark,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = tone == LearnCardTone.dark;
    final iconColor = isDark ? AppColors.gold : AppColors.creamLight;
    final titleColor = AppColors.creamLight;
    final subtitleColor = isDark
        ? AppColors.mist
        : AppColors.creamLight.withValues(alpha: 0.75);
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? AppColors.ink : AppColors.primary,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.serif(
                      fontSize: AppTypography.bodyLarge,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                      letterSpacing: 0.85,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: AppTypography.caption,
                      color: subtitleColor,
                      letterSpacing: 0.55,
                    ),
                  ),
                ],
              ),
            ),
            TrukuChevron(color: iconColor),
          ],
        ),
      ),
    );
  }
}
