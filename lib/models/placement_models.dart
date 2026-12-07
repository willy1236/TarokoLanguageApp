// 對應 /api/quiz/placement/{start,answer,submit}、/api/listening/placement/{start,answer,submit}
// 規格參考：Truku_backend 說明文件/API/單字學習.md、聽力測驗.md
//
// start/answer 回應形狀與現有 quiz_models.dart/listening_models.dart 完全相同，
// 直接重用 QuizQuestion/ListeningQuestion.fromJson。submit 回應的 result_level
// 是建議起始等級，閱讀與聽力的逐題詳解都使用 QuizItemDetail。

import 'history_models.dart';
import 'quiz_models.dart';
import 'listening_models.dart';

// 單字分級：題目形狀與一般 quiz 相同（有 direction/prompt），重用 QuizQuestion。
class QuizPlacementSession {
  final String sessionId;
  final bool resumed;
  final int totalQuestions;
  final List<QuizQuestion> questions;

  const QuizPlacementSession({
    required this.sessionId,
    required this.resumed,
    required this.totalQuestions,
    required this.questions,
  });

  factory QuizPlacementSession.fromJson(Map<String, dynamic> json) {
    final questions = (json['questions'] as List<dynamic>? ?? [])
        .map((e) => QuizQuestion.fromJson(e as Map<String, dynamic>))
        .toList();
    return QuizPlacementSession(
      sessionId: json['session_id'] as String,
      resumed: json['resumed'] as bool? ?? false,
      totalQuestions: json['total_questions'] as int? ?? questions.length,
      questions: questions,
    );
  }
}

// 聽力分級的題目以音檔出題，選項語言由每題的 answer_lang 決定。
class ListeningPlacementSession {
  final String sessionId;
  final bool resumed;
  final int totalQuestions;
  final List<ListeningQuestion> questions;

  const ListeningPlacementSession({
    required this.sessionId,
    required this.resumed,
    required this.totalQuestions,
    required this.questions,
  });

  factory ListeningPlacementSession.fromJson(Map<String, dynamic> json) {
    final questions = (json['questions'] as List<dynamic>? ?? [])
        .map((e) => ListeningQuestion.fromJson(e as Map<String, dynamic>))
        .toList();
    return ListeningPlacementSession(
      sessionId: json['session_id'] as String,
      resumed: json['resumed'] as bool? ?? false,
      totalQuestions: json['total_questions'] as int? ?? questions.length,
      questions: questions,
    );
  }
}

class PlacementResultItem {
  final String questionId;
  final int order;
  final bool isCorrect;
  final ListeningAnswerRef? yourAnswer;
  final ListeningAnswerRef correctAnswer;
  // 聽力分級以音檔出題，沒有這兩個欄位。
  final String? direction;
  final String? prompt;
  final QuizItemDetail? detail;

  /// 這題的音檔，交卷後每題都有（包含作答時沒給音檔的中文題）。
  /// 閱讀分級回在 `audio_url`、聽力分級回在 `prompt_audio_url`。
  final String? audioUrl;

  const PlacementResultItem({
    required this.questionId,
    required this.order,
    required this.isCorrect,
    required this.yourAnswer,
    required this.correctAnswer,
    this.direction,
    this.prompt,
    this.detail,
    this.audioUrl,
  });

  factory PlacementResultItem.fromJson(Map<String, dynamic> json) {
    ListeningAnswerRef? parseAnswerRef(dynamic raw) {
      if (raw == null) return null;
      final map = raw as Map<String, dynamic>;
      if (map['option_id'] == null) return null;
      return ListeningAnswerRef.fromJson(map);
    }

    return PlacementResultItem(
      questionId: json['question_id'] as String,
      order: json['order'] as int,
      isCorrect: json['is_correct'] as bool? ?? false,
      yourAnswer: parseAnswerRef(json['your_answer']),
      correctAnswer: parseAnswerRef(json['correct_answer'])!,
      direction: json['direction'] as String?,
      prompt: json['prompt'] as String?,
      audioUrl:
          json['audio_url'] as String? ?? json['prompt_audio_url'] as String?,
      detail: json['detail'] == null
          ? null
          : QuizItemDetail.fromJson(json['detail'] as Map<String, dynamic>),
    );
  }
}

class PlacementResult {
  final String sessionId;
  final int score;
  final int total;
  final String resultLevel;
  final String completedAt;
  final List<PlacementResultItem> results;

  const PlacementResult({
    required this.sessionId,
    required this.score,
    required this.total,
    required this.resultLevel,
    required this.completedAt,
    required this.results,
  });

  factory PlacementResult.fromJson(Map<String, dynamic> json) {
    return PlacementResult(
      sessionId: json['session_id'] as String,
      score: json['score'] as int,
      total: json['total'] as int,
      resultLevel: json['result_level'] as String? ?? '',
      completedAt: json['completed_at'] as String? ?? '',
      results: (json['results'] as List<dynamic>? ?? [])
          .map((e) => PlacementResultItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class PlacementAnswer {
  final String questionId;
  final int selectedOptionId;

  const PlacementAnswer({
    required this.questionId,
    required this.selectedOptionId,
  });

  Map<String, dynamic> toJson() => {
    'question_id': questionId,
    'selected_option_id': selectedOptionId,
  };
}
