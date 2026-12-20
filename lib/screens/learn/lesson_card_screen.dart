import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_icon_size.dart';
import '../../models/history_models.dart';
import '../../models/quiz_models.dart';
import '../../models/quiz_scope.dart';
import '../../services/display_mode_controller.dart';
import '../../services/guest_mode_controller.dart';
import '../../services/learn_service.dart';
import '../history/history_screen.dart';
import '../history/quiz_history_detail_screen.dart';
import '../../shared/widgets/app_toast.dart';
import 'quiz_flow/quiz_conflict_dialog.dart';
import 'quiz_flow/quiz_flow_adapters.dart';
import 'quiz_flow/quiz_flow_controller.dart';
import 'quiz_flow/quiz_flow_view.dart';
import 'quiz_flow/quiz_scope_label.dart';
import '../../core/constants/app_typography.dart';

/// 單字測驗（指定級別與範圍）。作答流程見 [QuizFlowController]；完成後在本頁顯示分數。
class LessonCardScreen extends StatefulWidget {
  final String level;

  final QuizScope scope;

  const LessonCardScreen({super.key, required this.level, required this.scope});

  @override
  State<LessonCardScreen> createState() => _LessonCardScreenState();
}

class _LessonCardScreenState extends State<LessonCardScreen> {
  /// 建立時讀一次：身分切換一律靠導頁重建，與 GuestGate 一致。
  final bool _isGuest = guestModeController.isGuest;

  final _audio = QuizAudio();

  /// questionId → 出題方向，題卡說明用。
  Map<String, String> _directions = const {};
  late final QuizFlowController<QuizResult> _flow = QuizFlowController(
    start: () async {
      final s = await LearnService.startQuiz(widget.level, widget.scope);
      _directions = {for (final q in s.questions) q.questionId: q.direction};
      return QuizFlowSession(
        sessionId: s.sessionId,
        level: s.level,
        conflictingLevel: s.conflictingLevel,
        scope: s.scope,
        conflictingScope: s.conflictingScope,
        questions: quizQuestionsToFlow(s.questions),
      );
    },
    saveAnswer: (sessionId, questionId, optionId) =>
        LearnService.answerQuestion(
          sessionId: sessionId,
          questionId: questionId,
          selectedOptionId: optionId,
        ),
    submit: (sessionId, answers) => LearnService.submitQuiz(sessionId, [
      for (final a in answers)
        QuizAnswer(questionId: a.questionId, selectedOptionId: a.optionId),
    ]),
    emptyMessage: pickModeText('此級別目前沒有可用的題目，請稍後再試', kids: '這一關還沒有題目，等一下再來看看'),
    confirmConflict: (current, wanted) => showQuizConflictDialog(
      context,
      title: pickModeText('有未完成的測驗', kids: '你有還沒做完的練習'),
      subject: '測驗',
      current: current,
      wanted: wanted,
    ),
    abandon: LearnService.abandonQuiz,
    onAbandonNotice: (message) {
      if (mounted) showAppToast(context, message);
    },
    onSaveFailed: (e) {
      debugPrint('LessonCardScreen: 儲存答案失敗：$e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pickModeText('儲存答案失敗，請稍後再試', kids: '答案沒有存起來，等一下再試試')),
        ),
      );
    },
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _flow.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final keepGoing = await _flow.load();
    if (!keepGoing && mounted) Navigator.pop(context);
  }

  /// 續接舊 session 時，實際測驗的 level 可能跟使用者這次點的不同。
  String get _displayLevel => _flow.session?.level ?? widget.level;

  @override
  Widget build(BuildContext context) {
    // 標籤依 session 實際級別顯示，所以跟著 controller 重建。
    return ListenableBuilder(
      listenable: _flow,
      builder: (context, _) => QuizFlowView(
        controller: _flow,
        audio: _audio,
        unitCaption: 'VOCABULARY',
        unitTitle: context.modeText(
          '單字測驗 · $_displayLevel',
          kids: '單字練習 · $_displayLevel',
        ),
        cardCaption: (context, question) =>
            _directions[question.id] == 'zh_to_truku'
            ? context.modeText('看中文 · 選出族語', kids: '看一看，找出族語')
            : context.modeText('看族語 · 選出中文意思', kids: '看一看，選出意思'),
        onRetry: _load,
        onConfirm: _flow.confirmAndNext,
        doneBuilder: _buildResult,
      ),
    );
  }

  /// 訪客沒有測驗紀錄可查，直接用交卷回應顯示詳解。
  Widget _guestReview(BuildContext context, QuizResult result) {
    final session = _flow.session!;
    return QuizHistoryDetailScreen(
      sessionId: session.sessionId,
      level: _displayLevel,
      scopeLabel: quizScopeLabel(context, session.scope ?? widget.scope),
      detail: QuizHistoryDetail(
        sessionId: session.sessionId,
        score: result.score,
        total: result.total,
        completedAt: null,
        results: [
          for (final item in result.results)
            QuizHistoryResultItem.fromJson(item as Map<String, dynamic>),
        ],
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    final result = _flow.result!;
    final isGuest = _isGuest;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.modeText(
                '$_displayLevel · 測驗完成',
                kids: '$_displayLevel 完成了！',
              ),
              style: AppTypography.latin(
                fontSize: AppTypography.caption,
                fontStyle: FontStyle.italic,
                color: AppColors.inkMuted,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${result.score} / ${result.total}',
              style: AppTypography.serif(
                fontSize: AppTypography.display40,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                QuizBottomButton(
                  label: context.modeText('重新測驗', kids: '再玩一次'),
                  primary: false,
                  onTap: _load,
                ),
                const SizedBox(width: 10),
                QuizBottomButton(
                  label: context.modeText('返回 →', kids: '回去 →'),
                  primary: true,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(
              // 整列寬都可按，不只文字本身。
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                minimumSize: Size.fromHeight(AppIconSize.tapTargetOf(context)),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (routeContext) => isGuest
                      ? _guestReview(routeContext, result)
                      : const HistoryScreen(),
                ),
              ),
              child: Text(
                isGuest
                    ? context.modeText('查看詳解', kids: '看看我答得怎麼樣')
                    : context.modeText('查看測驗紀錄 →', kids: '看看我答得怎麼樣 →'),
                style: AppTypography.serif(
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                  letterSpacing: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
