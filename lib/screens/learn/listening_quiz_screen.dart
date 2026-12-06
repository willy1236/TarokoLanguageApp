import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../models/listening_models.dart';
import '../../models/quiz_scope.dart';
import '../../services/display_mode_controller.dart';
import '../../services/listening_service.dart';
import '../../shared/widgets/app_toast.dart';
import 'listening_correction_screen.dart';
import 'quiz_flow/quiz_conflict_dialog.dart';
import 'quiz_flow/quiz_flow_adapters.dart';
import 'quiz_flow/quiz_flow_controller.dart';
import 'quiz_flow/quiz_flow_view.dart';

/// 已知的聽力測驗模組專屬錯誤碼 → 繁中提示文字
/// 規格參考：說明文件/API/聽力測驗.md §0 模組專屬錯誤碼
///
/// 由 [QuizFlowView] 與 SnackBar 在 build 以外呼叫，所以用 [pickModeText]。
const _kidsSessionError = '這次練習出了問題，重新開始一次吧';

String? _listeningErrorMessage(Object? e) {
  if (e is! ApiException) return null;
  switch (e.code) {
    case 'ANSWER_COUNT_MISMATCH':
      return pickModeText('作答題數不完整，請重新確認每一題都已作答', kids: '還有題目沒有答喔');
    case 'QUESTION_ID_NOT_FOUND':
      return pickModeText('題目不屬於此次測驗，請重新開始測驗', kids: _kidsSessionError);
    case 'SESSION_NOT_FOUND':
      return pickModeText('找不到測驗紀錄，請重新開始測驗', kids: _kidsSessionError);
    case 'SESSION_ALREADY_COMPLETED':
      return pickModeText('此測驗已完成，請重新開始新的測驗', kids: _kidsSessionError);
    default:
      return null;
  }
}

class ListeningQuizScreen extends StatefulWidget {
  final String level;

  final QuizScope scope;

  const ListeningQuizScreen({
    super.key,
    required this.level,
    required this.scope,
  });

  @override
  State<ListeningQuizScreen> createState() => _ListeningQuizScreenState();
}

class _ListeningQuizScreenState extends State<ListeningQuizScreen> {
  final _audio = QuizAudio();

  /// questionId → 選項語言，題卡說明用。
  Map<String, ListeningAnswerLang> _answerLangs = const {};
  late final QuizFlowController<ListeningResult> _flow = QuizFlowController(
    start: () async {
      final s = await ListeningService.startListening(
        widget.level,
        widget.scope,
      );
      _answerLangs = {for (final q in s.questions) q.questionId: q.answerLang};
      return QuizFlowSession(
        sessionId: s.sessionId,
        level: s.level,
        conflictingLevel: s.conflictingLevel,
        scope: s.scope,
        conflictingScope: s.conflictingScope,
        questions: listeningQuestionsToFlow(s.questions),
      );
    },
    saveAnswer: ListeningService.answerListening,
    submit: (sessionId, answers) =>
        ListeningService.submitListening(sessionId, [
          for (final a in answers)
            ListeningAnswer(
              questionId: a.questionId,
              selectedOptionId: a.optionId,
            ),
        ]),
    emptyMessage: pickModeText(
      '此級別目前沒有可用的聽力題目，請稍後再試',
      kids: '這一關還沒有題目，等一下再來看看',
    ),
    confirmConflict: (current, wanted) => showQuizConflictDialog(
      context,
      title: pickModeText('有未完成的聽力測驗', kids: '你有還沒做完的聽力練習'),
      subject: '聽力測驗',
      current: current,
      wanted: wanted,
    ),
    // 一人只有一份作答中；刪掉後重新 start 沿用上面的 start（已帶 level、scope）。
    abandon: ListeningService.abandonListening,
    // 409 直接顯示後端訊息，不套 _listeningErrorMessage 的「此測驗已完成」。
    onAbandonNotice: (message) {
      if (mounted) showAppToast(context, message);
    },
    onSaveFailed: (e) {
      if (!mounted) return;
      final message =
          _listeningErrorMessage(e) ??
          apiErrorMessage(
            e,
            fallback: pickModeText('儲存答案失敗，請稍後再試', kids: '答案沒有存起來，等一下再試試'),
          );
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _confirm() async {
    final result = await _flow.confirmAndNext();
    if (result == null || !mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ListeningCorrectionScreen(result: result, level: _displayLevel),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 標籤依 session 實際級別顯示，所以跟著 controller 重建。
    return ListenableBuilder(
      listenable: _flow,
      builder: (context, _) => QuizFlowView(
        controller: _flow,
        audio: _audio,
        unitCaption: 'LISTENING · ${_displayLevel.toUpperCase()}',
        unitTitle: context.modeText(
          '聽力測驗 · $_displayLevel',
          kids: '聽力練習 · $_displayLevel',
        ),
        cardCaption: (context, question) =>
            _answerLangs[question.id] == ListeningAnswerLang.truku
            ? context.modeText('聆聽 · 選出聽到的族語', kids: '聽一聽，找出你聽到的')
            : context.modeText('聆聽 · 選出中文意思', kids: '聽一聽，選出意思'),
        onRetry: _load,
        onConfirm: _confirm,
        errorMessageOf: _listeningErrorMessage,
      ),
    );
  }
}
