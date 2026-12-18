import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../models/history_models.dart';
import '../../services/display_mode_controller.dart';
import '../../services/history_service.dart';
import 'history_review_card.dart';
import '../../core/constants/app_typography.dart';
import '../../shared/widgets/app_back_button.dart';

class QuizHistoryDetailScreen extends StatefulWidget {
  final String sessionId;
  final String level;
  final String? scopeLabel;

  /// 已經有詳解內容時直接顯示、不查歷史。訪客沒有測驗紀錄，用交卷回應帶進來。
  final QuizHistoryDetail? detail;

  const QuizHistoryDetailScreen({
    super.key,
    required this.sessionId,
    required this.level,
    required this.scopeLabel,
    this.detail,
  });

  @override
  State<QuizHistoryDetailScreen> createState() =>
      _QuizHistoryDetailScreenState();
}

class _QuizHistoryDetailScreenState extends State<QuizHistoryDetailScreen> {
  final _player = AudioPlayer();
  late Future<QuizHistoryDetail> _future;

  @override
  void initState() {
    super.initState();
    final detail = widget.detail;
    _future = detail != null
        ? Future.value(detail)
        : HistoryService.fetchQuizDetail(widget.sessionId);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.creamLight,
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<QuizHistoryDetail>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }
            if (snapshot.hasError) {
              return _buildError(snapshot.error);
            }
            return _buildContent(snapshot.data!);
          },
        ),
      ),
    );
  }

  Widget _buildContent(QuizHistoryDetail detail) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ScoreHeader(
          leading: const AppBackButton(onDark: true),
          title: [
            widget.level,
            context.modeText('單字學習測驗', kids: '單字練習'),
            ?widget.scopeLabel,
          ].join(' · '),
          score: detail.score,
          total: detail.total,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(
            children: [for (final item in detail.results) _buildItem(item)],
          ),
        ),
      ],
    );
  }

  Widget _buildItem(QuizHistoryResultItem item) {
    final d = item.detail;
    final text = reviewDetailText(
      d,
      isSentence: item.isSentence,
      wordSubtitle: d.en,
    );
    return ReviewCard(
      order: item.order,
      promptText: item.prompt,
      promptAudioUrl: item.audioUrl,
      isCorrect: item.isCorrect,
      yourAnswerText: item.yourAnswer.text,
      correctAnswerText: item.correctAnswer.text,
      detailTitle: text.title,
      detailSubtitle: text.subtitle,
      explanation: text.explanation,
      detailAudioUrl: d.audioUrl,
      imageUrl: item.imageUrl,
      player: _player,
      sessionId: widget.sessionId,
      questionId: item.questionId,
      questionType: 'quiz',
    );
  }

  Widget _buildError(Object? error) {
    final isSessionNotFound = error is ApiException && error.isSessionNotFound;
    final isSessionNotCompleted =
        error is ApiException && error.isSessionNotCompleted;
    final message = isSessionNotFound
        ? context.modeText('找不到此測驗紀錄', kids: '找不到這次練習')
        : isSessionNotCompleted
        ? context.modeText('此測驗仍進行中，請至測驗紀錄續接', kids: '這次練習還沒做完，回「我的練習」繼續玩')
        : (error is ApiException
              ? error.message
              : context.modeText('載入失敗，請稍後再試', kids: '載入不出來，等一下再試試'));
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.titleStyle(color: AppColors.ink),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.creamLight,
              ),
              child: const Text('返回'),
            ),
          ],
        ),
      ),
    );
  }
}
