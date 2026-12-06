// 單字測驗與聽力測驗共用的「選範圍、選級別、開始測驗」區塊。
//
// 範圍用說明卡、級別用膠囊，選好後按「開始測驗」才開始。範圍與選中的級別由
// 這裡保管：換範圍後題庫不足的級別會自動取消選取，開始鈕跟著停用。

import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';
import '../../models/level_info.dart';
import '../../models/quiz_scope.dart';
import '../../services/display_mode_controller.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/truku_widgets.dart';
import 'quiz_flow/quiz_scope_label.dart';

Color _levelColor(String level) {
  if (level.contains('高')) {
    return level.contains('中') ? AppColors.primary : AppColors.inkMuted;
  }
  if (level.contains('中')) return AppColors.gold;
  return AppColors.moss;
}

class QuizScopeLevelPicker extends StatefulWidget {
  final List<LevelInfo> levels;

  /// 範圍卡的說明文字；文案依顯示模式切換，所以由呼叫端在 build 時產生。
  final String Function(BuildContext context, QuizScope scope) scopeSubtitle;

  /// 沒有任何級別時顯示的文字。
  final String emptyText;

  /// 顯示選中級別的題數列（單字頁用；聽力頁沒有這份資料所以不顯示）。
  final bool showCounts;

  /// 推薦起始等級；只在膠囊上加星號，不預設選取。
  final String? recommendedLevel;

  final void Function(String level, QuizScope scope) onStart;

  const QuizScopeLevelPicker({
    super.key,
    required this.levels,
    required this.scopeSubtitle,
    required this.emptyText,
    required this.onStart,
    this.showCounts = false,
    this.recommendedLevel,
  });

  @override
  State<QuizScopeLevelPicker> createState() => _QuizScopeLevelPickerState();
}

class _QuizScopeLevelPickerState extends State<QuizScopeLevelPicker> {
  QuizScope _scope = QuizScope.word;
  String? _selectedLevel;

  /// 重抓後題庫可能變少，所以每次都對照目前的 levels，不只看有沒有選。
  LevelInfo? get _selected {
    for (final l in widget.levels) {
      if (l.level == _selectedLevel && l.canStart(_scope)) return l;
    }
    return null;
  }

  void _selectScope(QuizScope scope) {
    setState(() {
      _scope = scope;
      if (_selected == null || !_selected!.canStart(scope)) {
        _selectedLevel = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(context.modeText('選擇範圍', kids: '想練什麼？')),
        const SizedBox(height: 10),
        for (final scope in QuizScope.values) ...[
          QuizScopeCard(
            scope: scope,
            subtitle: widget.scopeSubtitle(context, scope),
            selected: _scope == scope,
            onTap: () => _selectScope(scope),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 12),
        _SectionLabel(context.modeText('選擇級別', kids: '選一個關卡')),
        const SizedBox(height: 10),
        if (widget.levels.isEmpty)
          Text(
            widget.emptyText,
            style: AppTypography.bodyLargeStyle(color: AppColors.inkMuted),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final level in widget.levels)
                QuizLevelChip(
                  level: level.level,
                  enabled: level.canStart(_scope),
                  selected: selected?.level == level.level,
                  isRecommended: level.level == widget.recommendedLevel,
                  onTap: () => setState(() => _selectedLevel = level.level),
                ),
            ],
          ),
        if (widget.showCounts && selected != null) ...[
          const SizedBox(height: 10),
          Text(
            _countText(selected, _scope),
            style: AppTypography.bodyStyle(color: AppColors.inkMuted),
          ),
        ],
        const SizedBox(height: 28),
        _StartButton(
          enabled: selected != null,
          onTap: () => widget.onStart(selected!.level, _scope),
        ),
      ],
    );
  }
}

String _countText(LevelInfo level, QuizScope scope) => switch (scope) {
  QuizScope.word => '${level.wordCount} 個單字',
  QuizScope.sentence => '${level.sentenceCount} 個句子',
  QuizScope.mixed => '${level.wordCount} 個單字・${level.sentenceCount} 個句子',
};

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const TrukuDiamond(size: 12, color: AppColors.primary, filled: true),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: AppTypography.serif(
              fontSize: AppTypography.bodyLarge,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              letterSpacing: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}

class QuizScopeCard extends StatelessWidget {
  final QuizScope scope;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const QuizScopeCard({
    super.key,
    required this.scope,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      selected: selected,
      child: Container(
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              quizScopeLabel(context, scope),
              style: AppTypography.titleStyle(
                color: selected ? AppColors.primary : AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: AppTypography.bodyStyle(color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class QuizLevelChip extends StatelessWidget {
  final String level;

  /// 題庫在目前範圍出不出得了題；false 時變灰、點了沒反應。
  final bool enabled;
  final bool selected;
  final bool isRecommended;
  final VoidCallback onTap;

  const QuizLevelChip({
    super.key,
    required this.level,
    required this.enabled,
    required this.selected,
    required this.onTap,
    this.isRecommended = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = _levelColor(level);
    return Pressable(
      onTap: enabled ? onTap : null,
      selected: selected,
      // 「推薦」只有星號圖示，沒有文字；補進語意讓讀屏聽得到。
      semanticLabel: isRecommended
          ? context.modeText('$level，推薦', kids: '$level，建議')
          : level,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? color : AppColors.creamLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? color : AppColors.creamDeep,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: selected ? AppColors.creamLight : color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                level,
                style: AppTypography.serif(
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.creamLight : AppColors.inkSoft,
                ),
              ),
              if (isRecommended) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.star,
                  size: 12,
                  color: selected ? AppColors.creamLight : AppColors.gold,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _StartButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: enabled ? onTap : null,
      child: Container(
        width: double.infinity,
        height: 52,
        decoration: BoxDecoration(
          color: enabled ? AppColors.primary : AppColors.creamDeep,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            context.modeText('開始測驗', kids: '開始'),
            style: AppTypography.serif(
              fontSize: AppTypography.bodyLarge,
              fontWeight: FontWeight.w600,
              color: enabled ? AppColors.creamLight : AppColors.fog,
              letterSpacing: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
