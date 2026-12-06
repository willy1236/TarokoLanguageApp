// 單字、聽力測驗共用的「有未完成的舊測驗」對話框：續接、放棄改測、返回三選一；
// 選放棄時再確認一次（已作答的題目不會保留），取消就回到三選一。

import 'package:flutter/material.dart';

import '../../../services/display_mode_controller.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import 'quiz_flow_controller.dart';
import 'quiz_scope_label.dart';

/// [subject] 是訊息裡對這份測驗的稱呼，例如「測驗」「聽力測驗」。
Future<QuizConflictChoice> showQuizConflictDialog(
  BuildContext context, {
  required String title,
  required String subject,
  required QuizTarget current,
  required QuizTarget wanted,
}) async {
  String name(BuildContext context, QuizTarget target) {
    final scope = target.scope;
    return scope == null
        ? target.level
        : '${target.level}・${quizScopeLabel(context, scope)}';
  }

  while (true) {
    if (!context.mounted) return QuizConflictChoice.back;
    final choice = await showDialog<QuizConflictChoice>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final oldName = name(ctx, current);
        final wantedName = name(ctx, wanted);
        return AppDialog(
          title: title,
          message: ctx.modeText(
            '你還有未完成的「$oldName」$subject，'
            '要繼續完成，還是放棄它改測「$wantedName」？',
            kids: '你在「$oldName」還沒做完，要繼續做，還是改玩「$wantedName」？',
          ),
          primaryText: ctx.modeText('繼續「$oldName」測驗', kids: '繼續玩「$oldName」'),
          onPrimary: () => Navigator.pop(ctx, QuizConflictChoice.resume),
          stackSecondary: true,
          secondary: [
            (
              ctx.modeText('放棄舊測驗，開始「$wantedName」', kids: '改玩「$wantedName」'),
              () => Navigator.pop(ctx, QuizConflictChoice.abandon),
            ),
            ('返回', () => Navigator.pop(ctx, QuizConflictChoice.back)),
          ],
        );
      },
    );
    if (choice != QuizConflictChoice.abandon) {
      return choice ?? QuizConflictChoice.back;
    }
    if (!context.mounted) return QuizConflictChoice.back;
    final oldName = name(context, current);
    final wantedName = name(context, wanted);
    final sure = await showConfirmDialog(
      context,
      title: pickModeText('放棄「$oldName」$subject？', kids: '不玩「$oldName」了嗎？'),
      message: pickModeText('已作答的題目不會保留，確定要放棄嗎？', kids: '剛剛答的題目會不見喔'),
      confirmText: pickModeText('放棄並開始「$wantedName」', kids: '改玩「$wantedName」'),
      cancelText: pickModeText('取消', kids: '先不要'),
      barrierDismissible: false,
    );
    if (sure) return QuizConflictChoice.abandon;
  }
}
