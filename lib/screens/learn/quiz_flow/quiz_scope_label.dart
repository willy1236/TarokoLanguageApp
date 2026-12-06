import 'package:flutter/widgets.dart';

import '../../../models/quiz_scope.dart';
import '../../../services/display_mode_controller.dart';

/// 範圍的顯示名稱；兒童模式同名，與後端 `scope_label` 一致。
String quizScopeLabel(BuildContext context, QuizScope scope) => switch (scope) {
  QuizScope.word => context.modeText('單字', kids: '單字'),
  QuizScope.sentence => context.modeText('句子', kids: '句子'),
  QuizScope.mixed => context.modeText('單字＋句子', kids: '單字＋句子'),
};
