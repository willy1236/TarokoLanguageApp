// 訪客模式驗收測試（三）：訪客作答閱讀與聽力測驗。
// 依 docs/tickets/2026-12-17_訪客模式_任務拆解.md T-03 的驗收條件與實作設計。
//
// 取代的人工重測：用訪客身分選等級與範圍做完一份測驗，看成績與詳解；中途離開再進來；
// 找找看有沒有分級測驗、測驗紀錄、題目回報的入口；再用會員身分確認原本的流程沒變。
//
// 題數用 3 題（聽力 2 題）而不是 10 題：題數只影響迴圈次數，不是不同的行為。
// 「交卷後小米幣與連續學習天數不變」「直接打被擋的測驗端點回 403」是後端行為，不在這裡。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/main.dart' show navigatorKey;
import 'package:flutter_application_1/screens/learn/quiz_scope_level_picker.dart';
import 'package:flutter_application_1/services/category_service.dart';
import 'package:flutter_application_1/services/session_service.dart';

import '../helpers/fixtures.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/guest_mode_app.dart';
import '../helpers/guest_mode_backend.dart';
import '../helpers/widget_test_helpers.dart';

const _options = ['你好嗎？', '你要去哪裡？'];
const _prompts = ['Embiyax su hug?', 'Mnsa su hug?', 'Ima ka su?'];

Map<String, dynamic> _question(int n) => {
  'question_id': 'q$n',
  'order': n,
  'item_type': 'sentence',
  'direction': 'truku_to_zh',
  'prompt': _prompts[n - 1],
  'prompt_audio_url': null,
  'image_url': null,
  'selected_option_id': null,
  'options': [
    for (var i = 0; i < _options.length; i++)
      {'option_id': i + 1, 'text': _options[i]},
  ],
};

Map<String, dynamic> _session({
  String id = 's1',
  String level = '初級',
  String scope = 'sentence',
  String? conflictingLevel,
  String? conflictingScope,
  int? selectedForFirst,
}) => {
  'session_id': id,
  'level': level,
  'scope': scope,
  'resumed': conflictingLevel != null || selectedForFirst != null,
  'conflicting_level': conflictingLevel,
  'conflicting_scope': conflictingScope,
  'total_questions': 3,
  'questions': [
    for (var n = 1; n <= 3; n++)
      {
        ..._question(n),
        if (n == 1 && selectedForFirst != null)
          'selected_option_id': selectedForFirst,
      },
  ],
};

/// 交卷回應：每題的詳解格式同測驗紀錄詳情（get_api_history_quiz_detail_scope.json）。
Map<String, dynamic> _submitResult() => {
  'session_id': 's1',
  'scope': 'sentence',
  'score': 2,
  'total': 3,
  'completed_at': '2026-12-17T10:35:00Z',
  'results': [
    for (var n = 1; n <= 3; n++)
      {
        'question_id': 'q$n',
        'order': n,
        'item_type': 'sentence',
        'direction': 'truku_to_zh',
        'prompt': _prompts[n - 1],
        'audio_url': null,
        'image_url': null,
        'is_correct': n != 3,
        'your_answer': {'option_id': 1, 'text': _options[0]},
        'correct_answer': {
          'option_id': n == 3 ? 2 : 1,
          'text': _options[n == 3 ? 1 : 0],
        },
        'detail': {
          'type': 'sentence',
          'id': 5000 + n,
          'truku': _prompts[n - 1],
          'zh': _options[n == 3 ? 1 : 0],
          'en': null,
          'audio_url': null,
          'image_url': null,
          'category': null,
          'level': '初級',
          'explanation': '第$n題的詳解',
          'context': '問候',
          'source': 'conversation',
        },
      },
  ],
};

Map<String, dynamic> _listeningSession() => {
  'session_id': 'l1',
  'mode': null,
  'scope': 'sentence',
  'level': '初級',
  'resumed': false,
  'conflicting_level': null,
  'conflicting_scope': null,
  'total_questions': 2,
  'questions': [
    for (var n = 1; n <= 2; n++)
      {
        'question_id': 'q-00$n',
        'order': n,
        'item_type': n == 1 ? 'word' : 'sentence',
        'answer_lang': n == 1 ? 'zh' : 'truku',
        'prompt_audio_url': null,
        'image_url': null,
        'selected_option_id': null,
        'options': n == 1
            ? [
                {'option_id': 101, 'text': '狗'},
                {'option_id': 205, 'text': '貓'},
              ]
            : [
                {'option_id': 5012, 'text': 'Embiyax su hug?'},
                {'option_id': 5120, 'text': 'Mnsa su hug?'},
              ],
      },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final realSignInAsGuest = SessionService.signInAsGuest;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(secureStorage: false, audio: true);
    resetGuestGlobals();
    CategoryService.reset();
  });
  tearDown(() {
    restoreHttp();
    resetGuestGlobals();
    SessionService.signInAsGuest = realSignInAsGuest;
  });

  GuestModeBackend scriptedBackend() {
    final backend = newBackend();
    backend.scripted.addAll({
      'POST /api/quiz/start': _session(),
      'PATCH /api/quiz/answer': <String, dynamic>{},
      'POST /api/quiz/submit': _submitResult(),
      'POST /api/quiz/abandon': <String, dynamic>{},
      'POST /api/listening/start': _listeningSession(),
      'PATCH /api/listening/answer': <String, dynamic>{},
      'POST /api/listening/submit': (loadSpecFixtureMap(
        'post_api_listening_submit_scope.json',
      )..remove('_source')),
      'POST /api/listening/abandon': <String, dynamic>{},
      'GET /api/history': {
        'records': <Object>[],
        'page_info': {'next_cursor': null, 'has_more': false},
      },
    });
    return backend;
  }

  /// 學習分頁 → 單字測驗 → 選範圍「句子」與等級 → 開始測驗。
  Future<void> startReadingQuiz(WidgetTester tester) async {
    await tapTab(tester, '學習影音');
    await tapText(tester, '單字測驗');
    await tapFinder(tester, find.widgetWithText(QuizScopeCard, '句子'), '範圍：句子');
    await tapText(tester, '初級');
    await tapText(tester, '開始測驗');
  }

  /// 依序答完 [n] 題（每題都選第一個選項）。
  Future<void> answerAll(WidgetTester tester, int n) async {
    for (var i = 1; i <= n; i++) {
      await tapText(tester, _options[0]);
      await tapText(tester, i == n ? '完成測驗 →' : '下一題 →');
    }
  }

  group('閱讀測驗', () {
    testWidgets('given 訪客 when 選範圍與等級做完測驗 then 看到成績與每題詳解，沒有碰測驗紀錄', (
      tester,
    ) async {
      final backend = scriptedBackend();
      await startAsGuest(tester, backend);
      usePhoneSurface(tester, size: const Size(414, 2400));

      await startReadingQuiz(tester);
      expect(find.text(_prompts[0]), findsWidgets, reason: '第一題出現');
      await answerAll(tester, 3);

      expect(backend.callsTo('POST', '/api/quiz/start').single.body, {
        'level': '初級',
        'scope': 'sentence',
      });
      expect(backend.callsTo('PATCH', '/api/quiz/answer'), hasLength(3));
      final submit =
          backend.callsTo('POST', '/api/quiz/submit').single.body as Map;
      expect(submit['session_id'], 's1');
      expect(submit['answers'], hasLength(3));

      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('查看詳解'), findsOneWidget);
      expect(find.text('查看測驗紀錄 →'), findsNothing);

      await tapText(tester, '查看詳解');

      for (final prompt in _prompts) {
        expect(find.text(prompt), findsWidgets, reason: '每題都有詳解：$prompt');
      }
      expect(find.text('回報問題'), findsNothing, reason: '訪客沒有題目回報');
      expect(
        backend.requests.where((r) => r.url.path.startsWith('/api/history')),
        isEmpty,
        reason: '詳解用交卷回應組成，不打測驗紀錄',
      );
      expect(backend.blocked, isEmpty);
    });

    testWidgets('given 訪客 then 學習頁與單字測驗頁看不到分級測驗、測驗紀錄、最近練習，也不打 /history', (
      tester,
    ) async {
      final backend = scriptedBackend();
      await startAsGuest(tester, backend);

      await tapTab(tester, '學習影音');
      expect(find.text('單字測驗'), findsOneWidget);
      expect(find.text('聽力測驗'), findsOneWidget);
      expect(find.textContaining('分級測驗'), findsNothing);
      expect(find.text('測驗紀錄'), findsNothing);

      await tapText(tester, '單字測驗');
      expect(find.text('選擇範圍'), findsOneWidget, reason: '能選範圍與等級');
      expect(find.textContaining('分級測驗'), findsNothing);
      expect(find.text('最近練習'), findsNothing);
      expect(find.text('尚無練習紀錄'), findsNothing);

      navigatorKey.currentState!.pop();
      await pumpFrames(tester);
      await tapText(tester, '聽力測驗');
      expect(find.text('選擇範圍'), findsOneWidget);
      expect(find.textContaining('分級測驗'), findsNothing);
      expect(find.text('最近練習'), findsNothing);

      expect(
        backend.requests.where((r) => r.url.path.startsWith('/api/history')),
        isEmpty,
      );
      expect(backend.blocked, isEmpty);
      expect(find.textContaining('失敗'), findsNothing);
    });

    testWidgets('given 有未完成的測驗 when 訪客選放棄重來 then 放棄舊的、再開新的', (tester) async {
      final backend = scriptedBackend();
      backend.scripted['POST /api/quiz/start'] = [
        _session(
          id: 'old',
          level: '中級',
          scope: 'word',
          conflictingLevel: '初級',
          conflictingScope: 'sentence',
        ),
        _session(id: 'new'),
      ];
      await startAsGuest(tester, backend);

      await startReadingQuiz(tester);
      expect(find.text('有未完成的測驗'), findsOneWidget);
      await tapFinder(tester, find.textContaining('放棄舊測驗，開始'), '放棄舊測驗');
      await tapFinder(tester, find.textContaining('放棄並開始'), '確認放棄');

      expect(backend.callsTo('POST', '/api/quiz/abandon').single.body, {
        'session_id': 'old',
      });
      expect(backend.callsTo('POST', '/api/quiz/start'), hasLength(2));
      expect(find.text(_prompts[0]), findsWidgets, reason: '新測驗的第一題');
      expect(backend.blocked, isEmpty);
    });

    testWidgets('given 有未完成的測驗 when 訪客選繼續 then 回到原本的測驗，不放棄', (tester) async {
      final backend = scriptedBackend();
      backend.scripted['POST /api/quiz/start'] = _session(
        id: 'old',
        level: '中級',
        scope: 'word',
        conflictingLevel: '初級',
        conflictingScope: 'sentence',
      );
      await startAsGuest(tester, backend);

      await startReadingQuiz(tester);
      await tapFinder(tester, find.textContaining('繼續「'), '繼續舊測驗');

      expect(find.text(_prompts[0]), findsWidgets);
      expect(find.textContaining('中級'), findsWidgets, reason: '顯示的是舊測驗的級別');
      expect(backend.callsTo('POST', '/api/quiz/abandon'), isEmpty);
      expect(backend.blocked, isEmpty);
    });

    testWidgets('given 會員 when 做完測驗 then 維持原本的最近練習與查看測驗紀錄，沒有查看詳解', (
      tester,
    ) async {
      final backend = scriptedBackend();
      await startAsMember(tester, backend);

      await startReadingQuiz(tester);
      await answerAll(tester, 3);

      expect(find.text('查看測驗紀錄 →'), findsOneWidget);
      expect(find.text('查看詳解'), findsNothing);
      expect(
        backend.callsTo('GET', '/api/history'),
        isNotEmpty,
        reason: '會員的單字測驗頁照舊載入最近練習',
      );
    });
  });

  group('聽力測驗', () {
    testWidgets('given 訪客 when 做完聽力測驗 then 看到每題訂正，沒有回報問題，不打 /history', (
      tester,
    ) async {
      final backend = scriptedBackend();
      await startAsGuest(tester, backend);
      usePhoneSurface(tester, size: const Size(414, 2400));

      await tapTab(tester, '學習影音');
      await tapText(tester, '聽力測驗');
      expect(find.text('最近練習'), findsNothing);
      expect(find.textContaining('分級測驗'), findsNothing);
      await tapFinder(
        tester,
        find.widgetWithText(QuizScopeCard, '句子'),
        '範圍：句子',
      );
      await tapText(tester, '初級');
      await tapText(tester, '開始測驗');

      await tapText(tester, '狗');
      await tapText(tester, '下一題 →');
      await tapText(tester, 'Embiyax su hug?');
      await tapText(tester, '完成測驗 →');

      expect(find.text('初級 · 聽力測驗訂正'), findsOneWidget);
      expect(find.text('回報問題'), findsNothing, reason: '訪客沒有題目回報');
      expect(
        backend.requests.where((r) => r.url.path.startsWith('/api/history')),
        isEmpty,
      );
      expect(backend.callsTo('POST', '/api/listening/submit'), hasLength(1));
      expect(backend.blocked, isEmpty);
    });
  });
}
