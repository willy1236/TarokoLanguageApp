// 聽力分級測驗作答畫面。流程與聽力測驗共用 QuizFlowController，
// 差異：不需選 mode/level、submit 走 PlacementService、
// 完成後導向 PlacementResultScreen 顯示建議等級。
// 規格參考：Truku_backend docs/superpowers/specs/2026-08-17-quiz-listening-placement-design.md

import 'package:flutter/material.dart';

import '../../models/listening_models.dart';
import '../../models/placement_models.dart';
import '../../services/display_mode_controller.dart';
import '../../services/placement_service.dart';
import 'placement_done_screen.dart';
import 'placement_result_screen.dart';
import 'quiz_flow/quiz_flow_adapters.dart';
import 'quiz_flow/quiz_flow_controller.dart';
import 'quiz_flow/quiz_flow_view.dart';

class ListeningPlacementScreen extends StatefulWidget {
  const ListeningPlacementScreen({super.key});

  @override
  State<ListeningPlacementScreen> createState() =>
      _ListeningPlacementScreenState();
}

class _ListeningPlacementScreenState extends State<ListeningPlacementScreen> {
  final _audio = QuizAudio();

  /// questionId → 選項語言，題卡說明用。
  Map<String, ListeningAnswerLang> _answerLangs = const {};
  late final QuizFlowController<PlacementResult> _flow = QuizFlowController(
    start: () async {
      final s = await PlacementService.startListeningPlacement();
      _answerLangs = {for (final q in s.questions) q.questionId: q.answerLang};
      return QuizFlowSession(
        sessionId: s.sessionId,
        scope: null,
        conflictingScope: null,
        questions: listeningQuestionsToFlow(s.questions),
      );
    },
    saveAnswer: (sessionId, questionId, optionId) =>
        PlacementService.answerListeningPlacement(
          sessionId: sessionId,
          questionId: questionId,
          selectedOptionId: optionId,
        ),
    submit: (sessionId, answers) =>
        PlacementService.submitListeningPlacement(sessionId, [
          for (final a in answers)
            PlacementAnswer(
              questionId: a.questionId,
              selectedOptionId: a.optionId,
            ),
        ]),
    onSaveFailed: (_) {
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
    _flow.load();
  }

  @override
  void dispose() {
    _flow.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final result = await _flow.confirmAndNext();
    if (result == null || !mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (routeContext) => PlacementResultScreen(
          result: result,
          title: routeContext.modeText('聽力分級測驗', kids: '聽力關卡挑戰'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return QuizFlowView(
      controller: _flow,
      audio: _audio,
      unitCaption: context.modeText(
        'PLACEMENT · 聽力分級測驗',
        kids: 'PLACEMENT · 聽力關卡挑戰',
      ),
      unitTitle: context.modeText(
        '橫跨四個等級，找出最適合你的起點',
        kids: '從簡單到難都有，看看你該從哪一關開始',
      ),
      unitTitleSize: 16,
      cardCaption: (context, question) =>
          _answerLangs[question.id] == ListeningAnswerLang.truku
          ? context.modeText('聆聽 · 選出聽到的族語', kids: '聽一聽，找出你聽到的')
          : context.modeText('聆聽 · 選出中文意思', kids: '聽一聽，選出意思'),
      onRetry: _flow.load,
      onConfirm: _confirm,
      errorMessageOf: placementErrorMessage,
      retryable: (e) => !isAlreadyPlaced(e),
      errorBuilder: (context, e) => isAlreadyPlaced(e)
          ? PlacementDoneView(
              title: context.modeText('聽力分級測驗', kids: '聽力關卡挑戰'),
              levelOf: (user) => user.listeningSuggestedLevel,
            )
          : null,
    );
  }
}
