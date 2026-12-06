// 四支測驗畫面（單字測驗、單字分級、聽力測驗、聽力分級）共用的作答流程：
// 開始／續接 → 逐題作答（即時落地）→ 最後一題補漏 → 送出。
//
// 各畫面的 session／題目型別不同（QuizOption.id vs ListeningOption.optionId、
// 有沒有 prompt 文字），由畫面把後端 model 轉成這裡的 QuizFlow* 視圖再交給
// controller；controller 不碰 BuildContext，導頁、對話框、SnackBar 都經由
// 注入的回呼交回畫面，因此可以直接用假函式單元測試。

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../models/quiz_scope.dart';
import '../../../services/learn_refresh_notifier.dart';

class QuizFlowOption {
  final int id;
  final String text;

  const QuizFlowOption({required this.id, required this.text});
}

class QuizFlowQuestion {
  final String id;

  /// 題幹文字；聽力題沒有（只聽音檔）。
  final String? prompt;
  final String? audioUrl;
  final List<QuizFlowOption> options;

  /// 續接時後端回報的既有作答。
  final int? selectedOptionId;

  final String? imageUrl;
  final bool isSentence;

  const QuizFlowQuestion({
    required this.id,
    this.prompt,
    this.audioUrl,
    required this.options,
    this.selectedOptionId,
    this.imageUrl,
    this.isSentence = false,
  });
}

class QuizFlowSession {
  final String sessionId;

  /// 實際測驗的級別；續接舊 session 時可能跟使用者這次點的不同。
  final String? level;

  /// 後端回報「你想開始的級別」與未完成 session 衝突時，帶使用者這次想開的級別。
  final String? conflictingLevel;

  /// 實際測驗的範圍；沒有範圍概念的測驗（分級）是 null。
  /// 兩個範圍欄位都要呼叫端明寫：漏帶時編譯得過的話，衝突判斷與對話框會無聲少掉範圍。
  final QuizScope? scope;

  /// 同 [conflictingLevel]：範圍衝突時帶使用者這次想開的範圍。
  final QuizScope? conflictingScope;
  final List<QuizFlowQuestion> questions;

  const QuizFlowSession({
    required this.sessionId,
    this.level,
    this.conflictingLevel,
    required this.scope,
    required this.conflictingScope,
    required this.questions,
  });
}

typedef QuizFlowAnswer = ({String questionId, int optionId});

/// 衝突時用來指稱一份測驗：級別加範圍。
typedef QuizTarget = ({String level, QuizScope? scope});

enum QuizFlowPhase { loading, error, quiz, done }

/// 有未完成的舊測驗時，使用者在衝突對話框的選擇。
enum QuizConflictChoice {
  /// 續接舊測驗。
  resume,

  /// 放棄舊測驗，改開使用者這次想測的級別。
  abandon,

  /// 都不要，返回上一頁。
  back,
}

class QuizFlowController<R> extends ChangeNotifier {
  final Future<QuizFlowSession> Function() _start;
  final Future<void> Function(String sessionId, String questionId, int optionId)
  _saveAnswer;
  final Future<R> Function(String sessionId, List<QuizFlowAnswer> answers)
  _submit;

  /// 有衝突時問使用者怎麼處理舊 session。沒注入 [abandon] 時不應給出放棄選項；
  /// 若仍回 [QuizConflictChoice.abandon]，視同返回。
  final Future<QuizConflictChoice> Function(
    QuizTarget current,
    QuizTarget wanted,
  )?
  confirmConflict;

  /// 放棄舊 session（後端刪掉它），之後 controller 會重新 start。
  final Future<void> Function(String sessionId)? abandon;

  /// 放棄時後端回 409 SESSION_ALREADY_COMPLETED（舊測驗剛好已交卷）的訊息；
  /// 畫面顯示後 controller 照樣重新 start。
  final void Function(String message)? onAbandonNotice;

  /// 非 null 時，沒有題目視為錯誤並顯示這段訊息；null 則不檢查。
  final String? emptyMessage;

  /// 單題即時儲存失敗（不擋作答，但必須讓使用者知道）。
  final void Function(Object error)? onSaveFailed;

  QuizFlowController({
    required this._start,
    required this._saveAnswer,
    required this._submit,
    this.confirmConflict,
    this.abandon,
    this.onAbandonNotice,
    this.emptyMessage,
    this.onSaveFailed,
  });

  QuizFlowPhase _phase = QuizFlowPhase.loading;
  Object? _error;
  QuizFlowSession? _session;
  int _currentIndex = 0;
  final Map<String, int> _answers = {};
  bool _submitting = false;
  R? _result;
  bool _disposed = false;

  QuizFlowPhase get phase => _phase;
  Object? get error => _error;
  QuizFlowSession? get session => _session;
  int get currentIndex => _currentIndex;
  R? get result => _result;
  int get total => _session?.questions.length ?? 0;
  bool get isLast => _currentIndex == total - 1;
  QuizFlowQuestion get current => _session!.questions[_currentIndex];
  int? get selectedOptionId => _session == null ? null : _answers[current.id];

  /// 開始或續接。回傳 false 表示使用者在衝突對話框選擇返回。
  ///
  /// 選擇放棄時先放棄舊 session 再重新 start；重新 start 若又衝突（例如另一台
  /// 裝置剛開了新測驗）就再問一次，不直接續接。
  Future<bool> load() async {
    _set(() => _phase = QuizFlowPhase.loading);
    try {
      var session = await _start();
      while (true) {
        if (_disposed) return true;
        final empty = emptyMessage;
        if (empty != null && session.questions.isEmpty) {
          _fail(
            ApiException(statusCode: 0, code: 'NO_QUESTIONS', message: empty),
          );
          return true;
        }
        final conflicted =
            session.conflictingLevel != null ||
            session.conflictingScope != null;
        final confirm = confirmConflict;
        if (!conflicted || confirm == null) break;
        final current = (level: session.level ?? '', scope: session.scope);
        // 後端只回有衝突的那一項，另一項沿用舊值。
        final choice = await confirm(current, (
          level: session.conflictingLevel ?? current.level,
          scope: session.conflictingScope ?? current.scope,
        ));
        if (_disposed) return true;
        if (choice == QuizConflictChoice.resume) break;
        final abandonOld = abandon;
        if (choice == QuizConflictChoice.back || abandonOld == null) {
          return false;
        }
        await _abandon(abandonOld, session.sessionId);
        if (_disposed) return true;
        session = await _start();
      }
      _apply(session);
    } catch (e) {
      if (!_disposed) _fail(e);
    }
    return true;
  }

  Future<void> _abandon(
    Future<void> Function(String sessionId) abandonOld,
    String sessionId,
  ) async {
    try {
      await abandonOld(sessionId);
    } on ApiException catch (e) {
      // 舊測驗剛好已交卷：沒有東西可放棄，告知使用者後照樣開新測驗。
      if (!e.isSessionAlreadyCompleted) rethrow;
      if (!_disposed) onAbandonNotice?.call(e.message);
    }
    // 舊測驗已不在進行中：通知等級選擇頁與測驗紀錄頁重抓。
    LearnRefreshNotifier.bump();
  }

  void _apply(QuizFlowSession session) {
    _answers
      ..clear()
      ..addAll({
        for (final q in session.questions)
          if (q.selectedOptionId != null) q.id: q.selectedOptionId!,
      });
    // 續接時跳到第一題還沒作答的位置；全部答過就停在最後一題等送出。
    final firstUnanswered = session.questions.indexWhere(
      (q) => !_answers.containsKey(q.id),
    );
    _set(() {
      _session = session;
      _currentIndex = firstUnanswered == -1
          ? session.questions.length - 1
          : firstUnanswered;
      _result = null;
      _error = null;
      _phase = QuizFlowPhase.quiz;
    });
  }

  /// 選取選項並即時落地，中途退出下次仍能續接。
  void select(int optionId) {
    final session = _session;
    if (session == null || _phase != QuizFlowPhase.quiz) return;
    final questionId = current.id;
    _set(() => _answers[questionId] = optionId);
    _saveAnswer(session.sessionId, questionId, optionId).catchError((Object e) {
      // 交卷已完成後才到的單題請求會回 409 SESSION_ALREADY_COMPLETED，答案已隨交卷落地，忽略即可。
      if (e is ApiException && e.isSessionAlreadyCompleted) return;
      if (!_disposed) onSaveFailed?.call(e);
    });
  }

  /// 下一題；最後一題時先跳回第一個漏答的題目，全部答完才送出。
  /// 送出成功回傳結果（phase 變 done），其餘情況回傳 null。
  Future<R?> confirmAndNext() async {
    final session = _session;
    if (_submitting || session == null || selectedOptionId == null) {
      return null;
    }
    if (!isLast) {
      _set(() => _currentIndex += 1);
      return null;
    }
    final gap = session.questions.indexWhere(
      (q) => !_answers.containsKey(q.id),
    );
    if (gap != -1) {
      _set(() => _currentIndex = gap);
      return null;
    }

    _submitting = true;
    _set(() => _phase = QuizFlowPhase.loading);
    try {
      final result = await _submit(session.sessionId, [
        for (final q in session.questions)
          (questionId: q.id, optionId: _answers[q.id]!),
      ]);
      if (_disposed) return null;
      _set(() {
        _result = result;
        _phase = QuizFlowPhase.done;
      });
      // 交卷已落地：通知測驗紀錄頁與等級選擇頁重抓（四支測驗畫面共用這條路徑）。
      LearnRefreshNotifier.bump();
      return result;
    } catch (e) {
      if (!_disposed) _fail(e);
      return null;
    } finally {
      _submitting = false;
    }
  }

  void _fail(Object e) => _set(() {
    _error = e;
    _phase = QuizFlowPhase.error;
  });

  void _set(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
