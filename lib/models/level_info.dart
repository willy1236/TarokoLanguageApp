// 對應 GET /api/levels 回傳的單一 level 統計
// SELECT level, COUNT(*) FROM words WHERE audio_url IS NOT NULL GROUP BY level

import 'quiz_scope.dart';

class LevelInfo {
  /// 一份測驗的題數；題庫少於這個數量後端出不了題。
  static const _questionsPerQuiz = 10;

  final String level;
  final int wordCount;
  final int sentenceCount;

  const LevelInfo({
    required this.level,
    required this.wordCount,
    this.sentenceCount = 0,
  });

  /// 這個級別的題庫夠不夠出 [scope] 的測驗。混合範圍一類不夠時後端用另一類補，
  /// 所以看兩類相加。
  bool canStart(QuizScope scope) =>
      switch (scope) {
        QuizScope.word => wordCount,
        QuizScope.sentence => sentenceCount,
        QuizScope.mixed => wordCount + sentenceCount,
      } >=
      _questionsPerQuiz;

  factory LevelInfo.fromJson(Map<String, dynamic> json) {
    final level = (json['code'] ?? json['label'] ?? json['level']) as String?;
    if (level == null) {
      throw FormatException('LevelInfo: missing code/label/level', json);
    }
    final count =
        (json['available_words'] ?? json['word_count'] ?? json['count'])
            as num?;
    final sentences = json['available_sentences'] as num?;
    return LevelInfo(
      level: level,
      wordCount: count?.toInt() ?? 0,
      sentenceCount: sentences?.toInt() ?? 0,
    );
  }
}
