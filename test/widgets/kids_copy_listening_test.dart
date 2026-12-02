// T-03 驗收測試：聽力練習（選擇模式、作答、訂正）在三種顯示模式下的文案，
// 與兒童文案 360dp 不溢出。文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md
// 「聽力練習」段，其餘出現在這三個畫面的字串依文案範圍規則一併換成兒童版。
// 一般與精簡模式維持改版前的原文。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/models/listening_models.dart';
import 'package:flutter_application_1/screens/learn/listening_correction_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_mode_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_quiz_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/fixtures.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

// ── 共用 fixture ──────────────────────────────────────────────────────────────

Map<String, dynamic> _levels({
  List<String> names = const ['初級', '中級', '中高級', '高級'],
}) => {
  'levels': [
    for (final n in names) {'code': n, 'label': n, 'available_words': 100},
  ],
};

Map<String, dynamic> _me({String? listening}) => {
  ...loadFixtureMap('get_api_me.json'),
  'listening_suggested_level': listening,
};

Map<String, dynamic> _historyRecord({
  String status = 'in_progress',
  int answered = 3,
}) => {
  'type': 'listening',
  'type_label': '聽力測驗',
  'session_id': 'session-1',
  'status': status,
  'status_label': status == 'completed' ? '已完成' : '進行中',
  'level': '初級',
  'mode': 'word_to_zh',
  'mode_label': '聽單字選中文',
  'score': status == 'completed' ? 8 : null,
  'answered_count': answered,
  'total_questions': 10,
  'started_at': '2026-09-17T11:15:59.658Z',
  'last_active_at': '2026-09-17T11:16:07.243Z',
  'completed_at': status == 'completed' ? '2026-09-17T11:16:07.670Z' : null,
};

Map<String, dynamic> _history([
  List<Map<String, dynamic>> records = const [],
]) => {
  'records': records,
  'page_info': {'next_cursor': null, 'has_more': false},
};

Map<String, dynamic> _listeningSession({
  String level = '初級',
  String? conflictingLevel,
  int questions = 1,
}) => {
  'session_id': 'ls1',
  'mode': 'word_to_zh',
  'level': level,
  'resumed': false,
  'conflicting_level': conflictingLevel,
  'total_questions': questions,
  'questions': [
    for (var i = 1; i <= questions; i++)
      {
        'question_id': 'lq$i',
        'order': i,
        'prompt_audio_url': 'https://example.com/b.wav',
        'options': [
          {'option_id': 1, 'text': '教書'},
          {'option_id': 2, 'text': '唱歌'},
        ],
      },
  ],
};

Map<String, dynamic> _submitResult() => {
  'session_id': 'ls1',
  'mode': 'word_to_zh',
  'score': 0,
  'total': 1,
  'completed_at': '2026-09-17T00:00:00Z',
  'results': [
    {
      'question_id': 'lq1',
      'order': 1,
      'prompt_audio_url': 'https://example.com/b.wav',
      'is_correct': false,
      'your_answer': {'option_id': 2, 'text': '唱歌'},
      'correct_answer': {'option_id': 1, 'text': '教書'},
      'detail': {
        'type': 'word',
        'id': 1,
        'truku': 'qmpahang',
        'zh': '教書',
        'level': '初級',
        'audio_url': 'https://example.com/b.wav',
        'explanation': null,
      },
    },
  ],
};

ListeningResult _result() => ListeningResult.fromJson(_submitResult());

/// 兩種文案的對照：[standard] 是改版前原文，[kids] 是對照表的兒童版。
typedef _Copy = ({List<String> standard, List<String> kids});

void _expectCopy(_Copy copy, {required bool kids}) {
  final own = kids ? copy.kids : copy.standard;
  final other = kids ? copy.standard : copy.kids;
  for (final text in own) {
    expect(
      find.text(text),
      findsOneWidget,
      reason: '${kids ? '兒童' : '一般'}模式缺少「$text」',
    );
  }
  for (final text in other.where((t) => !own.contains(t))) {
    expect(
      find.text(text),
      findsNothing,
      reason: '${kids ? '兒童' : '一般'}模式不該出現「$text」',
    );
  }
}

/// 先確認要點的文字剛好一個，失敗時停在斷言而不是 tap 的內部錯誤。
Future<void> _tapText(WidgetTester tester, String text) async {
  expect(find.text(text), findsOneWidget, reason: '找不到要點的「$text」');
  // 題卡加了語速轉盤後，窄螢幕上按鈕可能在畫面外，先捲到看得見再點。
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
}

/// SnackBar 的文字在測試裡被判為 offstage，要關掉預設的 offstage 過濾才找得到。
Finder _snackText(String text) => find.text(text, skipOffstage: false);

/// 依 request path 分派假回應。值是 [Exception] 時丟出去（非 ApiException 的錯誤），
/// 是 [http.Response] 時原樣回，其餘當 JSON body 回 200。
void _installApi(Map<String, Object?> routes) {
  ApiClient.httpClient = MockClient((request) async {
    final path = request.url.path;
    if (!routes.containsKey(path)) {
      fail('測試沒有為 $path 準備假回應（${request.method} ${request.url}）');
    }
    final route = routes[path];
    if (route is Exception) throw route;
    if (route is http.Response) return route;
    return jsonResponse(route);
  });
}

Future<void> _settle(WidgetTester tester, {int times = 10}) =>
    pumpFrames(tester, times: times);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  // ── 選擇模式 ───────────────────────────────────────────────────────────────

  group('聽力練習選擇模式 ListeningModeScreen', () {
    const copy = (
      standard: [
        '聽力測驗',
        '選擇模式',
        '詞彙聽力．聽音辨義',
        '聽 Truku 發音，選中文意思',
        '詞彙聽力．聽音辨詞',
        '聽 Truku 發音，選正確 Truku 拼寫',
        '句子聽力．聽音辨義',
        '聽 Truku 句子，選中文意思',
        '選擇級別',
        '開始測驗',
        '最近練習',
        '尚無練習紀錄',
        '還沒做過分級測驗',
        '先做一次測驗，幫你找出適合的起始等級',
      ],
      kids: [
        '聽力練習',
        '你想怎麼玩？',
        '聽一聽，選一選',
        '聽族語，選出它的意思',
        '聽一聽，找一找',
        '聽族語，找出它怎麼寫',
        '聽句子，選意思',
        '聽一句族語，選出它在說什麼',
        '選一個關卡',
        '開始',
        '最近玩過的',
        '還沒有玩過',
        '還沒找過你的關卡',
        '先玩一次，幫你找到適合的關卡',
      ],
    );

    Future<void> pumpMode(
      WidgetTester tester,
      DisplayMode mode, {
      String? listening,
      List<String>? levels,
      List<Map<String, dynamic>> records = const [],
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      installMockClient({
        '/api/levels': levels == null ? _levels() : _levels(names: levels),
        '/api/me': _me(listening: listening),
        '/api/history': _history(records),
      });
      await pumpWithDisplayMode(tester, const ListeningModeScreen(), mode);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 顯示 then 三組模式標題與說明是兒童版', (tester) async {
      await pumpMode(tester, DisplayMode.kids);

      _expectCopy(copy, kids: true);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
        await pumpMode(tester, mode);

        _expectCopy(copy, kids: false);
      });
    }

    testWidgets('given 兒童模式 已有建議級別 when 顯示 then 「建議你從 中級 開始」', (tester) async {
      await pumpMode(tester, DisplayMode.kids, listening: '中級');

      expect(find.text('建議你從 中級 開始'), findsOneWidget);
      expect(find.text('你的推薦起始等級：中級'), findsNothing);
      expect(find.text('還沒找過你的關卡'), findsNothing);
    });

    testWidgets('given 一般模式 已有建議級別 when 顯示 then 維持「你的推薦起始等級：中級」', (
      tester,
    ) async {
      await pumpMode(tester, DisplayMode.standard, listening: '中級');

      expect(find.text('你的推薦起始等級：中級'), findsOneWidget);
      expect(find.text('建議你從 中級 開始'), findsNothing);
    });

    testWidgets('given 兒童模式 推薦級別 when 看級別 chip 的 Semantics then 是「中級，建議」', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpMode(tester, DisplayMode.kids, listening: '中級');

        expect(find.bySemanticsLabel(RegExp('中級，建議')), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('中級，推薦')), findsNothing);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('given 一般模式 推薦級別 when 看級別 chip 的 Semantics then 維持「中級，推薦」', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpMode(tester, DisplayMode.standard, listening: '中級');

        expect(find.bySemanticsLabel(RegExp('中級，推薦')), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('中級，建議')), findsNothing);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('given 兒童模式 沒有級別 when 顯示 then 「現在還沒有關卡喔」', (tester) async {
      await pumpMode(tester, DisplayMode.kids, levels: const []);

      expect(find.text('現在還沒有關卡喔'), findsOneWidget);
      expect(find.text('目前沒有可用的級別'), findsNothing);
    });

    testWidgets('given 一般模式 沒有級別 when 顯示 then 維持「目前沒有可用的級別」', (tester) async {
      await pumpMode(tester, DisplayMode.standard, levels: const []);

      expect(find.text('目前沒有可用的級別'), findsOneWidget);
      expect(find.text('現在還沒有關卡喔'), findsNothing);
    });

    testWidgets('given 兒童模式 有進行中的練習 when 顯示最近練習 then 「做到第 3 題」', (
      tester,
    ) async {
      await pumpMode(tester, DisplayMode.kids, records: [_historyRecord()]);

      expect(find.textContaining('做到第 3 題'), findsOneWidget);
      expect(find.text('已答 3/10'), findsNothing);
    });

    testWidgets('given 一般模式 有進行中的練習 when 顯示最近練習 then 維持「已答 3/10」', (
      tester,
    ) async {
      await pumpMode(tester, DisplayMode.standard, records: [_historyRecord()]);

      expect(find.text('已答 3/10'), findsOneWidget);
      expect(find.textContaining('做到第'), findsNothing);
    });

    testWidgets('given 兒童模式 載入級別失敗 when 顯示 then 「載入不出來，等一下再試試」', (
      tester,
    ) async {
      usePhoneSurface(tester);
      installMockClient({
        '/api/levels': errorResponse('SERVER_ERROR', status: 500),
        '/api/me': _me(),
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const ListeningModeScreen(),
        DisplayMode.kids,
      );
      await _settle(tester);

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
      expect(find.text('載入失敗，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 載入級別失敗 when 顯示 then 維持「載入失敗，請稍後再試」', (
      tester,
    ) async {
      usePhoneSurface(tester);
      installMockClient({
        '/api/levels': errorResponse('SERVER_ERROR', status: 500),
        '/api/me': _me(),
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const ListeningModeScreen(),
        DisplayMode.standard,
      );
      await _settle(tester);

      expect(find.text('載入失敗，請稍後再試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 在選擇模式畫面切到一般模式 then 三組標題立即換回原文', (
      tester,
    ) async {
      await pumpMode(tester, DisplayMode.kids);
      expect(find.text('聽一聽，選一選'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await _settle(tester, times: 3);

      expect(find.text('詞彙聽力．聽音辨義'), findsOneWidget);
      expect(find.text('聽一聽，選一選'), findsNothing);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示選擇模式 then 不溢出', (tester) async {
      await pumpMode(
        tester,
        DisplayMode.kids,
        listening: '中高級',
        records: [_historyRecord()],
        size: const Size(360, 640),
      );

      expect(find.text('聽一句族語，選出它在說什麼'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });

    testWidgets('given 兒童模式 沒做過分級 when 360dp 寬顯示橫幅與三組說明 then 不溢出', (
      tester,
    ) async {
      await pumpMode(tester, DisplayMode.kids, size: const Size(360, 640));

      expect(find.text('先玩一次，幫你找到適合的關卡'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 作答 ───────────────────────────────────────────────────────────────────

  group('聽力練習作答 ListeningQuizScreen', () {
    Future<void> pumpQuiz(
      WidgetTester tester,
      DisplayMode mode, {
      Object? start,
      Object? answer,
      Size size = const Size(414, 1400),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/listening/start': start ?? _listeningSession(),
        '/api/listening/answer': answer ?? <String, dynamic>{},
        '/api/listening/submit': _submitResult(),
        '/api/listening/abandon': <String, dynamic>{},
      });
      await pumpWithDisplayMode(
        tester,
        const ListeningQuizScreen(mode: 'word_to_zh', level: '初級'),
        mode,
      );
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 作答中 then 標題「聽力練習 · 初級」、說明「聽一聽，選一選」', (
      tester,
    ) async {
      await pumpQuiz(tester, DisplayMode.kids);

      expect(find.text('聽力練習 · 初級'), findsOneWidget);
      expect(find.text('聽一聽，選一選'), findsOneWidget);
      expect(find.text('聽力測驗 · 初級'), findsNothing);
      expect(find.text('聆聽 · 選出正確答案'), findsNothing);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 作答中 then 維持原文', (tester) async {
        await pumpQuiz(tester, mode);

        expect(find.text('聽力測驗 · 初級'), findsOneWidget);
        expect(find.text('聆聽 · 選出正確答案'), findsOneWidget);
        expect(find.text('聽力練習 · 初級'), findsNothing);
        expect(find.text('聽一聽，選一選'), findsNothing);
      });
    }

    testWidgets('given 兒童模式 when 作答完交卷 then 進入訂正頁，標題是「初級 · 看看哪裡答錯了」', (
      tester,
    ) async {
      await pumpQuiz(tester, DisplayMode.kids);

      await tester.tap(find.text('教書'));
      await _settle(tester, times: 3);
      await _tapText(tester, '做完了 →');
      await _settle(tester);

      expect(find.byType(ListeningCorrectionScreen), findsOneWidget);
      expect(find.text('初級 · 看看哪裡答錯了'), findsOneWidget);
      expect(find.text('初級 · 聽力測驗訂正'), findsNothing);
    });

    testWidgets('given 一般模式 when 作答完交卷 then 訂正頁標題維持「初級 · 聽力測驗訂正」', (
      tester,
    ) async {
      await pumpQuiz(tester, DisplayMode.standard);

      await tester.tap(find.text('教書'));
      await _settle(tester, times: 3);
      await _tapText(tester, '完成測驗 →');
      await _settle(tester);

      expect(find.byType(ListeningCorrectionScreen), findsOneWidget);
      expect(find.text('初級 · 聽力測驗訂正'), findsOneWidget);
      expect(find.text('初級 · 看看哪裡答錯了'), findsNothing);
    });

    testWidgets('given 兒童模式 沒有題目 when 開始 then 「這一關還沒有題目，等一下再來看看」', (
      tester,
    ) async {
      await pumpQuiz(
        tester,
        DisplayMode.kids,
        start: _listeningSession(questions: 0),
      );

      expect(find.text('這一關還沒有題目，等一下再來看看'), findsOneWidget);
      expect(find.text('此級別目前沒有可用的聽力題目，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 沒有題目 when 開始 then 維持原文', (tester) async {
      await pumpQuiz(
        tester,
        DisplayMode.standard,
        start: _listeningSession(questions: 0),
      );

      expect(find.text('此級別目前沒有可用的聽力題目，請稍後再試'), findsOneWidget);
    });

    group('有未完成的舊聽力練習', () {
      testWidgets('given 兒童模式 when 開始 then 標題「你有還沒做完的聽力練習」，訊息是兒童版', (
        tester,
      ) async {
        await pumpQuiz(
          tester,
          DisplayMode.kids,
          start: _listeningSession(conflictingLevel: '中高級'),
        );

        expect(find.text('你有還沒做完的聽力練習'), findsOneWidget);
        expect(find.text('你在「初級」還沒做完，要繼續做，還是改玩「中高級」？'), findsOneWidget);
        expect(find.text('繼續玩「初級」'), findsOneWidget);
        expect(find.text('改玩「中高級」'), findsOneWidget);
        expect(find.text('有未完成的聽力測驗'), findsNothing);
      });

      testWidgets('given 一般模式 when 開始 then 對話框維持原文', (tester) async {
        await pumpQuiz(
          tester,
          DisplayMode.standard,
          start: _listeningSession(conflictingLevel: '中高級'),
        );

        expect(find.text('有未完成的聽力測驗'), findsOneWidget);
        expect(
          find.text('你還有未完成的「初級」聽力測驗，要繼續完成，還是放棄它改測「中高級」？'),
          findsOneWidget,
        );
        expect(find.text('繼續「初級」測驗'), findsOneWidget);
        expect(find.text('放棄舊測驗，開始「中高級」'), findsOneWidget);
      });
    });

    group('頂部錯誤碼對應訊息', () {
      // 對照表「通用錯誤」：伺服器錯誤碼 → 原文／兒童版。
      const cases = <(String, int, String, String)>[
        ('ANSWER_COUNT_MISMATCH', 400, '作答題數不完整，請重新確認每一題都已作答', '還有題目沒有答喔'),
        ('QUESTION_ID_NOT_FOUND', 400, '題目不屬於此次測驗，請重新開始測驗', '這次練習出了問題，重新開始一次吧'),
        ('INVALID_MODE', 400, '測驗模式錯誤，請重新選擇模式', '這次練習出了問題，重新開始一次吧'),
        ('SESSION_NOT_FOUND', 404, '找不到測驗紀錄，請重新開始測驗', '這次練習出了問題，重新開始一次吧'),
        (
          'SESSION_ALREADY_COMPLETED',
          409,
          '此測驗已完成，請重新開始新的測驗',
          '這次練習出了問題，重新開始一次吧',
        ),
      ];

      for (final (code, status, standard, kids) in cases) {
        testWidgets('given 兒童模式 開始時回 $code when 顯示錯誤 then 「$kids」', (
          tester,
        ) async {
          await pumpQuiz(
            tester,
            DisplayMode.kids,
            start: errorResponse(code, status: status, message: '後端訊息'),
          );

          expect(find.text(kids), findsOneWidget);
          expect(find.text(standard), findsNothing);
        });

        testWidgets('given 一般模式 開始時回 $code when 顯示錯誤 then 維持「$standard」', (
          tester,
        ) async {
          await pumpQuiz(
            tester,
            DisplayMode.standard,
            start: errorResponse(code, status: status, message: '後端訊息'),
          );

          expect(find.text(standard), findsOneWidget);
          expect(find.text(kids), findsNothing);
        });
      }

      testWidgets('given 兒童模式 儲存答案時斷線 when 選答案 then 提示「答案沒有存起來，等一下再試試」', (
        tester,
      ) async {
        await pumpQuiz(
          tester,
          DisplayMode.kids,
          answer: http.ClientException('連線中斷'),
        );

        await tester.tap(find.text('教書'));
        await _settle(tester, times: 3);

        expect(_snackText('答案沒有存起來，等一下再試試'), findsOneWidget);
        expect(_snackText('儲存答案失敗，請稍後再試'), findsNothing);
      });

      testWidgets('given 一般模式 儲存答案時斷線 when 選答案 then 提示維持「儲存答案失敗，請稍後再試」', (
        tester,
      ) async {
        await pumpQuiz(
          tester,
          DisplayMode.standard,
          answer: http.ClientException('連線中斷'),
        );

        await tester.tap(find.text('教書'));
        await _settle(tester, times: 3);

        expect(_snackText('儲存答案失敗，請稍後再試'), findsOneWidget);
        expect(_snackText('答案沒有存起來，等一下再試試'), findsNothing);
      });

      testWidgets(
        'given 兒童模式 儲存答案回 QUESTION_ID_NOT_FOUND when 選答案 then 提示是兒童版',
        (tester) async {
          await pumpQuiz(
            tester,
            DisplayMode.kids,
            answer: errorResponse(
              'QUESTION_ID_NOT_FOUND',
              status: 400,
              message: '後端訊息',
            ),
          );

          await tester.tap(find.text('教書'));
          await _settle(tester, times: 3);

          expect(_snackText('這次練習出了問題，重新開始一次吧'), findsOneWidget);
          expect(_snackText('題目不屬於此次測驗，請重新開始測驗'), findsNothing);
        },
      );

      testWidgets(
        'given 一般模式 儲存答案回 QUESTION_ID_NOT_FOUND when 選答案 then 提示維持原文',
        (tester) async {
          await pumpQuiz(
            tester,
            DisplayMode.standard,
            answer: errorResponse(
              'QUESTION_ID_NOT_FOUND',
              status: 400,
              message: '後端訊息',
            ),
          );

          await tester.tap(find.text('教書'));
          await _settle(tester, times: 3);

          expect(_snackText('題目不屬於此次測驗，請重新開始測驗'), findsOneWidget);
        },
      );
    });

    testWidgets('given 兒童模式 when 360dp 寬作答並交卷進訂正頁 then 不溢出', (tester) async {
      await pumpQuiz(tester, DisplayMode.kids, size: const Size(360, 640));
      expect(find.text('聽力練習 · 初級'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('教書'));
      await _settle(tester, times: 3);
      await _tapText(tester, '做完了 →');
      await _settle(tester);
      expect(find.text('初級 · 看看哪裡答錯了'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('given 兒童模式 衝突對話框 when 360dp 寬 then 不溢出', (tester) async {
      await pumpQuiz(
        tester,
        DisplayMode.kids,
        start: _listeningSession(conflictingLevel: '中高級'),
        size: const Size(360, 640),
      );

      expect(find.text('你有還沒做完的聽力練習'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 訂正 ───────────────────────────────────────────────────────────────────

  group('聽力練習訂正 ListeningCorrectionScreen', () {
    Future<void> pumpCorrection(
      WidgetTester tester,
      DisplayMode mode, {
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      await pumpWithDisplayMode(
        tester,
        ListeningCorrectionScreen(result: _result(), level: '初級'),
        mode,
      );
      await _settle(tester, times: 3);
    }

    testWidgets('given 兒童模式 when 顯示 then 標題「初級 · 看看哪裡答錯了」、按鈕「再玩一次」「回去 →」', (
      tester,
    ) async {
      await pumpCorrection(tester, DisplayMode.kids);

      expect(find.text('初級 · 看看哪裡答錯了'), findsOneWidget);
      expect(find.text('再玩一次'), findsOneWidget);
      expect(find.text('回去 →'), findsOneWidget);
      for (final original in ['初級 · 聽力測驗訂正', '重新測驗', '返回 →']) {
        expect(find.text(original), findsNothing, reason: '不該出現原文「$original」');
      }
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
        await pumpCorrection(tester, mode);

        expect(find.text('初級 · 聽力測驗訂正'), findsOneWidget);
        expect(find.text('重新測驗'), findsOneWidget);
        expect(find.text('返回 →'), findsOneWidget);
        expect(find.text('初級 · 看看哪裡答錯了'), findsNothing);
        expect(find.text('再玩一次'), findsNothing);
        expect(find.text('回去 →'), findsNothing);
      });
    }

    testWidgets('given 兒童模式 when 360dp 寬顯示 then 不溢出', (tester) async {
      await pumpCorrection(
        tester,
        DisplayMode.kids,
        size: const Size(360, 640),
      );

      expect(find.text('初級 · 看看哪裡答錯了'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });
}
