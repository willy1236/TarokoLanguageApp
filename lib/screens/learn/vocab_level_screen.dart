import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../models/history_models.dart';
import '../../models/level_info.dart';
import '../../models/quiz_scope.dart';
import '../../services/display_mode_controller.dart';
import '../../services/history_service.dart';
import '../../services/learn_refresh_notifier.dart';
import '../../services/learn_service.dart';
import '../../services/user_service.dart';
import '../../shared/widgets/filter_pill.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/truku_widgets.dart';
import '../history/quiz_history_detail_screen.dart';
import 'lesson_card_screen.dart';
import 'quiz_flow/quiz_scope_label.dart';
import 'quiz_placement_screen.dart';
import '../../core/constants/app_typography.dart';
import '../../core/utils/date_format.dart';
import '../../shared/widgets/app_back_button.dart';

class VocabLevelScreen extends StatefulWidget {
  const VocabLevelScreen({super.key});

  @override
  State<VocabLevelScreen> createState() => _VocabLevelScreenState();
}

class _VocabLevelScreenState extends State<VocabLevelScreen> {
  late Future<List<LevelInfo>> _levelsFuture;
  late Future<HistoryListResult> _recentQuizzesFuture;
  String? _quizSuggestedLevel;
  bool _suggestedLevelLoaded = false;
  QuizScope _scope = QuizScope.word;

  @override
  void initState() {
    super.initState();
    _assignFutures();
    _loadSuggestedLevel();
    // 測驗交卷後（含從本頁進去的測驗、以及 popUntil 直接彈回首頁的聽力流程）
    // 重抓等級與最近練習。
    LearnRefreshNotifier.revision.addListener(_reload);
  }

  @override
  void dispose() {
    LearnRefreshNotifier.revision.removeListener(_reload);
    super.dispose();
  }

  void _assignFutures() {
    _levelsFuture = LearnService.fetchLevels();
    _recentQuizzesFuture = HistoryService.fetchHistory(type: 'quiz', limit: 5);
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
        _quizSuggestedLevel = user.quizSuggestedLevel;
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
      MaterialPageRoute(builder: (_) => const QuizPlacementScreen()),
    );
    _loadSuggestedLevel();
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
                  if (_suggestedLevelLoaded && _quizSuggestedLevel == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: _PlacementBanner(onTap: _goToPlacement),
                    ),
                  if (_suggestedLevelLoaded && _quizSuggestedLevel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: _PlacementResultBanner(
                        level: _quizSuggestedLevel!,
                      ),
                    ),
                  _buildSectionLabel(context.modeText('選擇範圍', kids: '想練什麼？')),
                  const SizedBox(height: 10),
                  _buildScopePicker(context),
                  const SizedBox(height: 20),
                  _buildSectionLabel(context.modeText('選擇級別', kids: '選一個關卡')),
                  const SizedBox(height: 10),
                  if (levels.isEmpty)
                    Text(
                      context.modeText('目前沒有可學習的級別', kids: '現在還沒有關卡喔'),
                      style: AppTypography.bodyLargeStyle(
                        color: AppColors.inkMuted,
                      ),
                    )
                  else
                    for (int i = 0; i < levels.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _LevelRow(
                        level: levels[i],
                        scope: _scope,
                        isRecommended:
                            _suggestedLevelLoaded &&
                            _quizSuggestedLevel != null &&
                            levels[i].level == _quizSuggestedLevel,
                      ),
                    ],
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

  Widget _buildScopePicker(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final scope in QuizScope.values)
          FilterPill(
            label: quizScopeLabel(context, scope),
            selected: scope == _scope,
            seniorMode: displayModeController.isSenior,
            onTap: () => setState(() => _scope = scope),
          ),
      ],
    );
  }

  Widget _buildRecentPractice() {
    return FutureBuilder<HistoryListResult>(
      future: _recentQuizzesFuture,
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
                onTap: () => _openQuizDetail(records[i]),
              ),
            ],
          ],
        );
      },
    );
  }

  void _openQuizDetail(HistoryRecord record) {
    if (!record.isCompleted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizHistoryDetailScreen(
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
          context.modeText('單字測驗', kids: '單字練習'),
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

Color _levelColor(String level) {
  if (level.contains('高')) {
    return level.contains('中') ? AppColors.primary : AppColors.inkMuted;
  }
  if (level.contains('中')) return AppColors.gold;
  return AppColors.moss;
}

class _LevelRow extends StatelessWidget {
  final LevelInfo level;
  final QuizScope scope;
  final bool isRecommended;

  const _LevelRow({
    required this.level,
    required this.scope,
    this.isRecommended = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = _levelColor(level.level);
    final textColor = isRecommended ? AppColors.creamLight : AppColors.ink;
    final enabled = level.canStart(scope);
    return Pressable(
      onTap: enabled
          ? () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    LessonCardScreen(level: level.level, scope: scope),
              ),
            )
          : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          decoration: BoxDecoration(
            color: isRecommended ? AppColors.ink : AppColors.cream,
            borderRadius: BorderRadius.circular(16),
            border: isRecommended
                ? null
                : Border.all(color: AppColors.creamDeep, width: 1),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              _buildDiamond(color),
              const SizedBox(width: 14),
              Expanded(child: _buildTextArea(textColor)),
              TrukuChevron(
                color: isRecommended ? AppColors.creamLight : AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiamond(Color color) {
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(52, 52),
            painter: _LevelDiamondPainter(color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildTextArea(Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          level.level,
          style: AppTypography.serif(
            fontSize: AppTypography.subtitle,
            fontWeight: FontWeight.w600,
            color: textColor,
            letterSpacing: 0.85,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          switch (scope) {
            QuizScope.word => '${level.wordCount} 個單字',
            QuizScope.sentence => '${level.sentenceCount} 個句子',
            QuizScope.mixed =>
              '${level.wordCount} 個單字・${level.sentenceCount} 個句子',
          },
          style: TextStyle(
            fontSize: AppTypography.caption,
            color: isRecommended
                ? AppColors.creamLight.withValues(alpha: 0.7)
                : AppColors.inkMuted,
            letterSpacing: 0.55,
          ),
        ),
      ],
    );
  }
}

class _LevelDiamondPainter extends CustomPainter {
  final Color color;

  const _LevelDiamondPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w * 26 / 52, h * 4 / 52)
      ..lineTo(w * 48 / 52, h * 26 / 52)
      ..lineTo(w * 26 / 52, h * 48 / 52)
      ..lineTo(w * 4 / 52, h * 26 / 52)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_LevelDiamondPainter old) => old.color != color;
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
    return GestureDetector(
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
    return GestureDetector(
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
