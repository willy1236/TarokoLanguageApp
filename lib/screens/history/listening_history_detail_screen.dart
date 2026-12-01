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

class ListeningHistoryDetailScreen extends StatefulWidget {
  final String sessionId;
  final String level;
  final String? modeLabel;

  const ListeningHistoryDetailScreen({
    super.key,
    required this.sessionId,
    required this.level,
    required this.modeLabel,
  });

  @override
  State<ListeningHistoryDetailScreen> createState() =>
      _ListeningHistoryDetailScreenState();
}

class _ListeningHistoryDetailScreenState
    extends State<ListeningHistoryDetailScreen> {
  final _player = AudioPlayer();
  late Future<ListeningHistoryDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = HistoryService.fetchListeningDetail(widget.sessionId);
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
        child: FutureBuilder<ListeningHistoryDetail>(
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

  Widget _buildContent(ListeningHistoryDetail detail) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Stack(
          children: [
            ScoreHeader(
              title:
                  '${widget.level} · ${widget.modeLabel ?? context.modeText('聽力測驗', kids: '聽力練習')}',
              score: detail.score,
              total: detail.total,
            ),
            Positioned(
              left: 8,
              top: 8,
              child: const AppBackButton(onDark: true),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          child: Column(
            children: [
              for (final item in detail.results)
                ReviewCard(
                  order: item.order,
                  promptText: null,
                  promptAudioUrl: item.promptAudioUrl,
                  isCorrect: item.isCorrect,
                  yourAnswerText: item.yourAnswer.text,
                  correctAnswerText: item.correctAnswer.text,
                  detailTitle: item.detail.type == 'word'
                      ? '${item.detail.truku ?? ''} · ${item.detail.zh}'
                      : item.detail.zh,
                  detailSubtitle: item.detail.context,
                  explanation: item.detail.explanation,
                  detailAudioUrl: item.detail.audioUrl,
                  player: _player,
                  sessionId: widget.sessionId,
                  questionId: item.questionId,
                  questionType: 'listening',
                ),
            ],
          ),
        ),
      ],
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
