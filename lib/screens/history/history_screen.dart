import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/history_models.dart';
import '../../models/page_info.dart';
import '../../services/history_service.dart';
import '../../services/learn_refresh_notifier.dart';
import '../learn/lesson_card_screen.dart';
import '../learn/listening_quiz_screen.dart';
import 'listening_history_detail_screen.dart';
import 'quiz_history_detail_screen.dart';
import '../../services/display_mode_controller.dart';
import '../../shared/widgets/async_state_view.dart';
import '../../shared/widgets/truku_empty_state.dart';
import '../../core/constants/app_typography.dart';
import '../../core/utils/date_format.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/filter_pill.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _scrollController = ScrollController();
  String? _typeFilter;
  String? _cursor;
  bool _loadingMore = false;
  bool _initialLoading = true;
  Object? _error;
  List<HistoryRecord> _records = [];

  /// 請求世代：切換篩選會重新載入第一頁，過期回應（含飛行中的分頁）忽略。
  int _reqGen = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadFirstPage();
    // 續做未完成的測驗、或在別處交卷後回到本頁，紀錄要跟著更新。
    LearnRefreshNotifier.revision.addListener(_onLearnRevision);
  }

  void _onLearnRevision() {
    if (mounted) _loadFirstPage();
  }

  @override
  void dispose() {
    LearnRefreshNotifier.revision.removeListener(_onLearnRevision);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _cursor == null) return;
    if (_scrollController.position.pixels >
        _scrollController.position.maxScrollExtent - 200) {
      _loadNextPage();
    }
  }

  Future<void> _loadFirstPage() async {
    final gen = ++_reqGen;
    setState(() {
      _initialLoading = true;
      // 飛行中的分頁請求已過期，不能再 append 進新篩選的清單。
      _loadingMore = false;
      _cursor = null;
      _error = null;
    });
    try {
      final result = await HistoryService.fetchHistory(type: _typeFilter);
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _records = result.records;
        _cursor = result.pageInfo.nextCursor;
        _initialLoading = false;
      });
    } catch (e) {
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _error = e;
        _initialLoading = false;
      });
    }
  }

  Future<void> _loadNextPage() async {
    final gen = _reqGen;
    setState(() => _loadingMore = true);
    try {
      final result = await HistoryService.fetchHistory(
        type: _typeFilter,
        cursor: _cursor,
      );
      if (!mounted || gen != _reqGen) return;
      setState(() {
        _records = appendUnique(_records, result.records, (r) => r.key);
        _cursor = result.pageInfo.nextCursor;
        _loadingMore = false;
      });
    } catch (e) {
      debugPrint('HistoryScreen._loadNextPage failed: $e');
      if (!mounted || gen != _reqGen) return;
      setState(() => _loadingMore = false);
    }
  }

  void _setFilter(String? type) {
    if (_typeFilter == type) return;
    setState(() => _typeFilter = type);
    _loadFirstPage();
  }

  void _onTapRecord(HistoryRecord record) {
    if (record.isCompleted) {
      if (record.isListening) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ListeningHistoryDetailScreen(
              sessionId: record.sessionId,
              level: record.level,
              modeLabel: record.modeLabel,
            ),
          ),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => QuizHistoryDetailScreen(
              sessionId: record.sessionId,
              level: record.level,
            ),
          ),
        );
      }
      return;
    }

    // 進行中
    if (record.isListening) {
      final mode = record.mode;
      if (mode == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              pickModeText('測驗資料異常，請重新開始聽力測驗', kids: '這次練習出了問題，重新開始一次吧'),
            ),
          ),
        );
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ListeningQuizScreen(mode: mode, level: record.level),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              LessonCardScreen(level: record.level, scope: record.scope),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      appBar: AppBar(
        leading: const AppBackButton(),
        backgroundColor: AppColors.creamLight,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.ink),
        title: Text(
          context.modeText('測驗紀錄', kids: '我的練習'),
          style: AppTypography.serif(
            fontSize: AppTypography.subtitle,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildFilterChips(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    final options = [
      (label: '全部', value: null),
      (label: context.modeText('單字學習', kids: '單字'), value: 'quiz'),
      (label: context.modeText('聽力測驗', kids: '聽力'), value: 'listening'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          for (final option in options) ...[
            FilterPill(
              label: option.label,
              selected: _typeFilter == option.value,
              onTap: () => _setFilter(option.value),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_initialLoading) return const TrukuLoadingView();
    if (_error != null) {
      return TrukuErrorView(
        error: _error,
        onRetry: _loadFirstPage,
        kidsCopy: context.isKidsMode,
      );
    }
    if (_records.isEmpty) {
      return TrukuEmptyState(
        icon: Icons.history,
        message: context.modeText('目前沒有測驗紀錄', kids: '還沒有練習'),
        subtitle: context.modeText('完成測驗或練習後，紀錄會出現在這裡。', kids: '做完練習，就會出現在這裡'),
        seniorMode: displayModeController.isSenior,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: _records.length + 1,
        itemBuilder: (context, index) {
          if (index == _records.length) {
            if (!_loadingMore) return const SizedBox.shrink();
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            );
          }
          final record = _records[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _HistoryRow(
              record: record,
              onTap: () => _onTapRecord(record),
            ),
          );
        },
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final HistoryRecord record;
  final VoidCallback onTap;

  const _HistoryRow({required this.record, required this.onTap});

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
                      _badge(record.typeLabel, AppColors.primary),
                      if (record.modeLabel != null)
                        _badge(record.modeLabel!, AppColors.moss),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.level,
                    style: AppTypography.titleStyle(color: AppColors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${record.statusLabel} · ${_timeLabel()}',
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
