import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../models/history_models.dart';
import '../../models/level_info.dart';
import '../../models/quiz_scope.dart';
import '../../services/history_service.dart';
import '../../services/learn_refresh_notifier.dart';
import '../../services/display_mode_controller.dart';
import '../../services/learn_service.dart';
import '../../services/user_service.dart';
import '../../shared/widgets/truku_widgets.dart';
import '../history/listening_history_detail_screen.dart';
import 'listening_placement_screen.dart';
import 'listening_quiz_screen.dart';
import 'quiz_flow/quiz_scope_label.dart';
import '../../core/constants/app_typography.dart';
import '../../core/utils/date_format.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/pressable.dart';

Color _levelColor(String level) {
  if (level.contains('高')) {
    return level.contains('中') ? AppColors.primary : AppColors.inkMuted;
  }
  if (level.contains('中')) return AppColors.gold;
  return AppColors.moss;
}

/// 文案依顯示模式切換，所以要在 build 時產生。
String _scopeSubtitle(BuildContext context, QuizScope scope) => switch (scope) {
  QuizScope.word => context.modeText('聽單字，每題選中文或族語', kids: '聽一聽，選出意思或族語'),
  QuizScope.sentence => context.modeText('聽句子，每題選中文或族語', kids: '聽一句族語，選出意思或原句'),
  QuizScope.mixed => context.modeText('單字和句子各 5 題', kids: '單字和句子都有'),
};

class ListeningModeScreen extends StatefulWidget {
  const ListeningModeScreen({super.key});

  @override
  State<ListeningModeScreen> createState() => _ListeningModeScreenState();
}

class _ListeningModeScreenState extends State<ListeningModeScreen> {
  late Future<List<LevelInfo>> _levelsFuture;
  late Future<HistoryListResult> _recentListeningFuture;
  QuizScope _selectedScope = QuizScope.word;
  String? _selectedLevel;
  String? _listeningSuggestedLevel;
  bool _suggestedLevelLoaded = false;

  @override
  void initState() {
    super.initState();
    _assignFutures();
    _loadSuggestedLevel();
    // 聽力訂正頁走 popUntil 直接彈回首頁，本頁會被 dispose；重新進來時靠 initState
    // 取得最新資料。若本頁仍在 stack 上，這條訂閱讓它即時更新。
    LearnRefreshNotifier.revision.addListener(_reload);
  }

  @override
  void dispose() {
    LearnRefreshNotifier.revision.removeListener(_reload);
    super.dispose();
  }

  void _assignFutures() {
    _levelsFuture = LearnService.fetchLevels();
    _recentListeningFuture = HistoryService.fetchHistory(
      type: 'listening',
      limit: 5,
    );
  }

  /// 重抓整頁。FutureBuilder 只認 Future 物件本身，不重新指派就永遠停在舊資料。
  Future<void> _reload() async {
    if (!mounted) return;
    setState(_assignFutures);
    await _loadSuggestedLevel();
  }

  Future<void> _loadSuggestedLevel() async {
    try {
      // 分級測驗會在後端改寫建議等級，快取的 user 是舊的，必須強制重抓。
      final user = await UserService.fetchMe(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _listeningSuggestedLevel = user.listeningSuggestedLevel;
        _suggestedLevelLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _suggestedLevelLoaded = true);
    }
  }

  Future<void> _goToPlacement() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ListeningPlacementScreen()),
    );
    _loadSuggestedLevel();
  }

  /// 切換範圍；已選的級別在新範圍出不了題就清掉。
  void _selectScope(QuizScope scope, List<LevelInfo> levels) {
    setState(() {
      _selectedScope = scope;
      if (!_canStartSelected(levels)) _selectedLevel = null;
    });
  }

  /// 重抓後題庫可能變少，所以開始前看目前的 [levels]，不只看有沒有選。
  bool _canStartSelected(List<LevelInfo> levels) => levels.any(
    (l) => l.level == _selectedLevel && l.canStart(_selectedScope),
  );

  void _start() {
    final level = _selectedLevel;
    if (level == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ListeningQuizScreen(level: level, scope: _selectedScope),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      body: SafeArea(
        child: FutureBuilder<List<LevelInfo>>(
          future: _levelsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }
            if (snapshot.hasError) {
              return _buildError(context, snapshot.error);
            }
            final levels = snapshot.data ?? const [];
            return RefreshIndicator(
              onRefresh: _reload,
              color: AppColors.primary,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  _buildHeader(context),
                  const SizedBox(height: 20),
                  if (_suggestedLevelLoaded && _listeningSuggestedLevel == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: _PlacementBanner(onTap: _goToPlacement),
                    ),
                  if (_suggestedLevelLoaded && _listeningSuggestedLevel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: _PlacementResultBanner(
                        level: _listeningSuggestedLevel!,
                      ),
                    ),
                  _buildSectionLabel(context.modeText('選擇範圍', kids: '想練什麼？')),
                  const SizedBox(height: 10),
                  for (final scope in QuizScope.values) ...[
                    _ScopeCard(
                      scope: scope,
                      selected: _selectedScope == scope,
                      onTap: () => _selectScope(scope, levels),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 12),
                  _buildSectionLabel(context.modeText('選擇級別', kids: '選一個關卡')),
                  const SizedBox(height: 10),
                  if (levels.isEmpty)
                    Text(
                      context.modeText('目前沒有可用的級別', kids: '現在還沒有關卡喔'),
                      style: AppTypography.bodyLargeStyle(
                        color: AppColors.inkMuted,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final level in levels)
                          _LevelChip(
                            level: level,
                            enabled: level.canStart(_selectedScope),
                            selected:
                                _selectedLevel == level.level &&
                                level.canStart(_selectedScope),
                            isRecommended:
                                _suggestedLevelLoaded &&
                                _listeningSuggestedLevel != null &&
                                level.level == _listeningSuggestedLevel,
                            onTap: () =>
                                setState(() => _selectedLevel = level.level),
                          ),
                      ],
                    ),
                  const SizedBox(height: 28),
                  _buildStartButton(context, _canStartSelected(levels)),
                  const SizedBox(height: 28),
                  _buildSectionLabel(context.modeText('最近練習', kids: '最近玩過的')),
                  const SizedBox(height: 10),
                  _buildRecentPractice(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRecentPractice() {
    return FutureBuilder<HistoryListResult>(
      future: _recentListeningFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
            ),
          );
        }
        final records = snapshot.data?.records ?? const [];
        if (records.isEmpty) {
          return Text(
            context.modeText('尚無練習紀錄', kids: '還沒有玩過'),
            style: AppTypography.bodyLargeStyle(color: AppColors.inkMuted),
          );
        }
        return Column(
          children: [
            for (int i = 0; i < records.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _RecentPracticeRow(
                record: records[i],
                onTap: () => _openListeningDetail(records[i]),
              ),
            ],
          ],
        );
      },
    );
  }

  void _openListeningDetail(HistoryRecord record) {
    if (!record.isCompleted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ListeningHistoryDetailScreen(
          sessionId: record.sessionId,
          level: record.level,
          scopeLabel: record.scopeLabel,
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        const AppBackButton(),
        const SizedBox(width: 12),
        Text(
          context.modeText('聽力測驗', kids: '聽力練習'),
          style: AppTypography.serif(
            fontSize: AppTypography.title,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String label) {
    return Row(
      children: [
        const TrukuDiamond(size: 12, color: AppColors.primary, filled: true),
        const SizedBox(width: 8),
        Text(
          label,
          style: AppTypography.serif(
            fontSize: AppTypography.bodyLarge,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildStartButton(BuildContext context, bool enabled) {
    return Pressable(
      onTap: enabled ? _start : null,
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

  Widget _buildError(BuildContext context, Object? error) {
    final isUnauthorized = isAuthError(error);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          isUnauthorized
              ? context.modeText('請先登入', kids: '要先登入喔')
              : context.modeText('載入失敗，請稍後再試', kids: '載入不出來，等一下再試試'),
          style: AppTypography.titleStyle(color: AppColors.ink),
        ),
      ),
    );
  }
}

class _ScopeCard extends StatelessWidget {
  final QuizScope scope;
  final bool selected;
  final VoidCallback onTap;

  const _ScopeCard({
    required this.scope,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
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
              _scopeSubtitle(context, scope),
              style: AppTypography.bodyStyle(color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelChip extends StatelessWidget {
  final LevelInfo level;

  /// 題庫在目前範圍出不出得了題。
  final bool enabled;
  final bool selected;
  final bool isRecommended;
  final VoidCallback onTap;

  const _LevelChip({
    required this.level,
    required this.enabled,
    required this.selected,
    required this.onTap,
    this.isRecommended = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = _levelColor(level.level);
    return Pressable(
      onTap: enabled ? onTap : null,
      selected: selected,
      // 「推薦」只有星號圖示，沒有文字；補進語意讓讀屏聽得到。
      semanticLabel: isRecommended
          ? context.modeText('${level.level}，推薦', kids: '${level.level}，建議')
          : level.level,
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
                level.level,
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

class _RecentPracticeRow extends StatelessWidget {
  final HistoryRecord record;
  final VoidCallback onTap;

  const _RecentPracticeRow({required this.record, required this.onTap});

  String _scoreLabel(BuildContext context) {
    if (record.isCompleted) {
      return '${record.score ?? 0} / ${record.totalQuestions}';
    }
    return context.modeText(
      '已答 ${record.answeredCount}/${record.totalQuestions}',
      kids: '做到第 ${record.answeredCount} 題／共 ${record.totalQuestions} 題',
    );
  }

  String _timeLabel() {
    final raw = record.completedAt ?? record.lastActiveAt;
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return formatDate(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = record.isCompleted;
    return Pressable(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.creamDeep),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 兒童模式右側分數字串較長，左欄變窄時徽章要能換行。
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _badge(record.statusLabel, AppColors.primary),
                      if (record.scopeLabel != null)
                        _badge(record.scopeLabel!, AppColors.moss),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.level,
                    style: AppTypography.titleStyle(color: AppColors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _timeLabel(),
                    style: const TextStyle(
                      fontSize: AppTypography.caption,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _scoreLabel(context),
                  style: AppTypography.serif(
                    fontSize: AppTypography.bodyLarge,
                    fontWeight: FontWeight.w700,
                    color: isCompleted ? AppColors.primary : AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(
                  Icons.chevron_right,
                  color: AppColors.inkMuted,
                  size: 18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _PlacementResultBanner extends StatelessWidget {
  final String level;

  const _PlacementResultBanner({required this.level});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        context.modeText('你的推薦起始等級：$level', kids: '建議你從 $level 開始'),
        style: AppTypography.titleStyle(color: AppColors.creamLight),
      ),
    );
  }
}

class _PlacementBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _PlacementBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.modeText('還沒做過分級測驗', kids: '還沒找過你的關卡'),
                    style: AppTypography.titleStyle(
                      color: AppColors.creamLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.modeText(
                      '先做一次測驗，幫你找出適合的起始等級',
                      kids: '先玩一次，幫你找到適合的關卡',
                    ),
                    style: AppTypography.bodyStyle(
                      color: AppColors.creamLight.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const TrukuChevron(color: AppColors.creamLight),
          ],
        ),
      ),
    );
  }
}
