// T-02 驗收測試：學習頁、單字練習、分級測驗在三種顯示模式下的文案，與兒童文案 360dp 不溢出。
// 文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md 的「學習頁」「單字練習」
// 「測驗共用流程」「分級測驗」段；一般與精簡模式維持改版前的原文。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/core/network/api_client.dart';

import 'package:flutter_application_1/models/listening_models.dart';
import 'package:flutter_application_1/models/placement_models.dart';
import 'package:flutter_application_1/screens/learn/learn_culture_screen.dart';
import 'package:flutter_application_1/screens/learn/learn_screen.dart';
import 'package:flutter_application_1/screens/learn/lesson_card_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_placement_screen.dart';
import 'package:flutter_application_1/screens/learn/placement_done_screen.dart';
import 'package:flutter_application_1/screens/learn/placement_result_screen.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_conflict_dialog.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_controller.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_view.dart';
import 'package:flutter_application_1/screens/learn/quiz_placement_screen.dart';
import 'package:flutter_application_1/screens/learn/vocab_level_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/fixtures.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

// ── 共用 fixture ──────────────────────────────────────────────────────────────

Map<String, dynamic> _levels({List<String> names = const ['初級', '中級']}) => {
  'levels': [
    for (final n in names) {'code': n, 'label': n, 'available_words': 100},
  ],
};

Map<String, dynamic> _me({String? quiz, String? listening}) => {
  ...loadFixtureMap('get_api_me.json'),
  'quiz_suggested_level': quiz,
  'listening_suggested_level': listening,
};

Map<String, dynamic> _historyRecord({
  String status = 'in_progress',
  int answered = 3,
}) => {
  'type': 'quiz',
  'type_label': '單字學習',
  'session_id': 'session-1',
  'status': status,
  'status_label': status == 'completed' ? '已完成' : '進行中',
  'level': '初級',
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

Map<String, dynamic> _quizSession({
  String level = '初級',
  String? conflictingLevel,
  bool withAudio = true,
  int questions = 1,
}) => {
  'session_id': 's1',
  'level': level,
  'resumed': false,
  'conflicting_level': conflictingLevel,
  'total_questions': questions,
  'questions': [
    for (var i = 1; i <= questions; i++)
      {
        'question_id': 'q$i',
        'order': i,
        'direction': 'zh_to_truku',
        'prompt': '孩童',
        'prompt_audio_url': withAudio ? 'https://example.com/a.wav' : null,
        'options': [
          {'option_id': 1, 'text': 'baga'},
          {'option_id': 2, 'text': 'laqi'},
        ],
      },
  ],
};

Map<String, dynamic> _listeningPlacementSession() => {
  'session_id': 'ls1',
  'resumed': false,
  'total_questions': 1,
  'questions': [
    {
      'question_id': 'lq1',
      'order': 1,
      'prompt_audio_url': 'https://example.com/b.wav',
      'options': [
        {'option_id': 1, 'text': '教書'},
        {'option_id': 2, 'text': '唱歌'},
      ],
    },
  ],
};

Map<String, dynamic> _placementSubmit({bool listening = false}) => {
  'session_id': 's1',
  'score': 0,
  'total': 1,
  'result_level': '中級',
  'completed_at': '2026-09-17T00:00:00Z',
  'results': [
    {
      'question_id': listening ? 'lq1' : 'q1',
      'order': 1,
      'item_type': 'word',
      'is_correct': false,
      if (listening) ...{
        'answer_lang': 'zh',
        'prompt_audio_url': 'https://example.com/b.wav',
      } else ...{
        'direction': 'zh_to_truku',
        'prompt': '孩童',
        'audio_url': 'https://example.com/b.wav',
      },
      'your_answer': {'option_id': 2, 'text': listening ? '小孩' : 'laqi'},
      'correct_answer': {'option_id': 1, 'text': listening ? '孩童' : 'baga'},
      'detail': {
        'type': 'word',
        'id': 1,
        'truku': 'baga',
        'zh': '孩童',
        'level': '中級',
        'audio_url': 'https://example.com/b.wav',
        'image_url': null,
      },
    },
  ],
};

/// 兩種文案的對照：[standard] 是改版前原文，[kids] 是對照表的兒童版。
/// 同一份清單同時餵給「該模式必須出現」與「另一模式必須不出現」。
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

/// 學習文化分頁會連帶載入影音與文章，這支只關心膠囊文字，其餘端點一律回 404。
void _installTabsMock() {
  ApiClient.httpClient = MockClient((request) async {
    switch (request.url.path) {
      case '/api/levels':
        return jsonResponse(_levels());
      case '/api/me':
        return jsonResponse(_me());
      default:
        return errorResponse('NOT_MOCKED', status: 404);
    }
  });
}

/// 先確認要點的文字剛好一個，失敗時停在斷言而不是 tap 的內部錯誤。
Future<void> _tapText(WidgetTester tester, String text) async {
  expect(find.text(text), findsOneWidget, reason: '找不到要點的「$text」');
  // 題卡加了語速轉盤後，窄螢幕上按鈕可能在畫面外，先捲到看得見再點。
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
}

/// 轉盤收在語速小按鈕的彈出面板裡，點小按鈕把面板打開。
Future<void> _openRateSheet(WidgetTester tester) async {
  await tester.tap(find.text('1.0x'));
  await tester.pumpAndSettle();
}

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

/// SnackBar 的文字在測試裡被判為 offstage，要關掉預設的 offstage 過濾才找得到。
Finder _snackText(String text) => find.text(text, skipOffstage: false);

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

  // ── 學習頁 ─────────────────────────────────────────────────────────────────

  group('學習頁 LearnScreen', () {
    const entryCopy = (
      standard: [
        '單字測驗',
        'SLHAYAN · 單字測驗',
        '選級別，測驗詞彙\n單字卡跟讀．答題挑戰',
        '聽力測驗',
        'ENDAAN · 聽力測驗',
        '聽發音，選出正確答案\n練耳朵．練反應',
        '分級測驗',
        'SMRMUN · 分級測驗',
        '先做一次測驗，找到最適合你的起始等級',
        '開始測驗',
        '測驗紀錄',
        '查看歷史測驗結果',
        '一句一句，把話說回來',
      ],
      kids: [
        '單字練習',
        'SLHAYAN · 單字練習',
        '選一個關卡\n看單字卡、跟著念、來答題',
        '聽力練習',
        'ENDAAN · 聽力練習',
        '聽一聽，選一選\n考考你的耳朵',
        '找出你的關卡',
        'SMRMUN · 找出你的關卡',
        '先玩一次，看看你該從哪一關開始',
        '開始',
        '我的練習',
        '看看以前做過的練習',
        '一句一句，學說族語',
      ],
    );

    Future<void> pumpLearn(
      WidgetTester tester,
      DisplayMode mode, {
      String? quiz,
      String? listening,
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/levels': _levels(),
        '/api/me': _me(quiz: quiz, listening: listening),
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const Scaffold(body: LearnScreen()),
        mode,
      );
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 顯示學習頁 then 入口卡片的標題、標籤、說明是兒童版', (tester) async {
      await pumpLearn(tester, DisplayMode.kids);

      _expectCopy(entryCopy, kids: true);
      expect(
        find.textContaining('個單字可以學', findRichText: true),
        findsOneWidget,
        reason: '頂部「可學單字」的數字後綴',
      );
      expect(
        find.textContaining('　個關卡', findRichText: true),
        findsOneWidget,
        reason: '頂部「個級別」的數字後綴',
      );
      expect(find.textContaining('可學單字', findRichText: true), findsNothing);
      expect(find.textContaining('個級別', findRichText: true), findsNothing);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示學習頁 then 維持原文', (tester) async {
        await pumpLearn(tester, mode);

        _expectCopy(entryCopy, kids: false);
        expect(find.textContaining('可學單字', findRichText: true), findsOneWidget);
        expect(find.textContaining('個級別', findRichText: true), findsOneWidget);
        expect(find.textContaining('個單字可以學', findRichText: true), findsNothing);
      });
    }

    testWidgets('given 兒童模式 已做過單字分級 when 顯示摘要卡 then 「建議你從這關開始」與「還沒玩過」', (
      tester,
    ) async {
      await pumpLearn(tester, DisplayMode.kids, quiz: '初級');

      expect(find.text('建議你從這關開始'), findsOneWidget);
      expect(find.text('單字 初級．聽力 還沒玩過'), findsOneWidget);
      expect(find.text('你的推薦起始等級'), findsNothing);
      expect(find.text('單字 初級．聽力 尚未測驗'), findsNothing);
    });

    testWidgets('given 一般模式 已做過單字分級 when 顯示摘要卡 then 維持原文', (tester) async {
      await pumpLearn(tester, DisplayMode.standard, quiz: '初級');

      expect(find.text('你的推薦起始等級'), findsOneWidget);
      expect(find.text('單字 初級．聽力 尚未測驗'), findsOneWidget);
      expect(find.text('建議你從這關開始'), findsNothing);
    });

    group('選擇分級測驗面板', () {
      const pickerCopy = (
        standard: [
          '選擇分級測驗',
          '單字分級測驗',
          '測驗詞彙量，找出合適起始等級',
          '聽力分級測驗',
          '測驗聽力理解，找出合適起始等級',
        ],
        kids: ['要先找哪一種關卡？', '單字關卡', '看看你認識多少單字', '聽力關卡', '看看你聽得懂多少'],
      );

      testWidgets('given 兒童模式 when 按「開始」 then 面板選項是「單字關卡」「聽力關卡」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.kids);

        await _tapText(tester, '開始');
        await _settle(tester);

        _expectCopy(pickerCopy, kids: true);
      });

      testWidgets('given 一般模式 when 按「開始測驗」 then 面板維持原文', (tester) async {
        await pumpLearn(tester, DisplayMode.standard);

        await _tapText(tester, '開始測驗');
        await _settle(tester);

        _expectCopy(pickerCopy, kids: false);
      });

      testWidgets('given 兒童模式 單字分級已完成 when 開面板 then 完成標記是「完成了」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.kids, quiz: '初級');

        await _tapText(tester, '建議你從這關開始');
        await _settle(tester);

        expect(find.text('完成了'), findsOneWidget);
        expect(find.text('已完成'), findsNothing);
        expect(find.text('看看你聽得懂多少'), findsOneWidget, reason: '聽力分級還沒做，維持說明');
      });

      testWidgets('given 一般模式 單字分級已完成 when 開面板 then 完成標記是「已完成」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.standard, quiz: '初級');

        await _tapText(tester, '你的推薦起始等級');
        await _settle(tester);

        expect(find.text('已完成'), findsOneWidget);
        expect(find.text('完成了'), findsNothing);
      });

      testWidgets('given 兒童模式 單字分級已完成 when 選「單字關卡」 then 已完成頁標題是「單字關卡挑戰」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.kids, quiz: '初級');

        await _tapText(tester, '建議你從這關開始');
        await _settle(tester);
        await _tapText(tester, '單字關卡');
        await _settle(tester);

        expect(find.byType(PlacementDoneScreen), findsOneWidget);
        expect(find.text('單字關卡挑戰'), findsOneWidget);
        expect(find.text('單字分級測驗'), findsNothing);
      });

      testWidgets('given 一般模式 單字分級已完成 when 選「單字分級測驗」 then 已完成頁標題維持「單字分級測驗」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.standard, quiz: '初級');

        await _tapText(tester, '你的推薦起始等級');
        await _settle(tester);
        await _tapText(tester, '單字分級測驗');
        await _settle(tester);

        expect(find.byType(PlacementDoneScreen), findsOneWidget);
        expect(find.text('單字分級測驗'), findsOneWidget);
        expect(find.text('單字關卡挑戰'), findsNothing);
      });

      testWidgets('given 兒童模式 聽力分級已完成 when 選「聽力關卡」 then 已完成頁標題是「聽力關卡挑戰」', (
        tester,
      ) async {
        await pumpLearn(tester, DisplayMode.kids, listening: '中級');

        await _tapText(tester, '建議你從這關開始');
        await _settle(tester);
        await _tapText(tester, '聽力關卡');
        await _settle(tester);

        expect(find.byType(PlacementDoneScreen), findsOneWidget);
        expect(find.text('聽力關卡挑戰'), findsOneWidget);
      });
    });

    testWidgets('given 兒童模式 when 在學習頁切到一般模式 then 文案立即換回原文', (tester) async {
      await pumpLearn(tester, DisplayMode.kids);
      expect(find.text('我的練習'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await _settle(tester, times: 3);

      expect(find.text('測驗紀錄'), findsOneWidget);
      expect(find.text('我的練習'), findsNothing);
    });

    testWidgets('given 兒童模式 進入測驗紀錄後切到一般模式 when 返回學習頁 then 文案已是一般模式', (
      tester,
    ) async {
      await pumpLearn(tester, DisplayMode.kids);
      await _tapText(tester, '我的練習');
      await _settle(tester);
      expect(find.text('還沒有練習'), findsOneWidget, reason: '已進入測驗紀錄頁');

      await displayModeController.setMode(DisplayMode.standard);
      await _settle(tester, times: 3);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await _settle(tester);

      expect(find.text('測驗紀錄'), findsOneWidget);
      expect(find.text('我的練習'), findsNothing);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示學習頁並開面板 then 不溢出', (tester) async {
      await pumpLearn(
        tester,
        DisplayMode.kids,
        quiz: '中高級',
        size: const Size(360, 640),
      );
      expect(find.text('建議你從這關開始'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await _tapText(tester, '建議你從這關開始');
      await _settle(tester);
      expect(find.text('要先找哪一種關卡？'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('given 兒童模式 還沒做過分級 when 360dp 寬顯示學習頁 then 不溢出', (tester) async {
      await pumpLearn(tester, DisplayMode.kids, size: const Size(360, 640));

      expect(find.text('我的練習'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 學習／影音／文章分頁 ───────────────────────────────────────────────────

  group('學習文化分頁 LearnCultureScreen', () {
    Future<void> pumpTabs(WidgetTester tester, DisplayMode mode) async {
      usePhoneSurface(tester, size: const Size(414, 1400));
      _installTabsMock();
      await pumpWithDisplayMode(tester, const LearnCultureScreen(), mode);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 顯示分頁膠囊 then 是「學習／影片／故事」', (tester) async {
      await pumpTabs(tester, DisplayMode.kids);

      expect(find.text('學習'), findsOneWidget);
      expect(find.text('影片'), findsOneWidget);
      expect(find.text('故事'), findsOneWidget);
      expect(find.text('影音'), findsNothing);
      expect(find.text('文章'), findsNothing);
    });

    testWidgets('given 一般模式 when 顯示分頁膠囊 then 是「學習／影音／文章」', (tester) async {
      await pumpTabs(tester, DisplayMode.standard);

      expect(find.text('學習'), findsOneWidget);
      expect(find.text('影音'), findsOneWidget);
      expect(find.text('文章'), findsOneWidget);
      expect(find.text('影片'), findsNothing);
      expect(find.text('故事'), findsNothing);
    });
  });

  // ── 單字練習（級別選擇） ───────────────────────────────────────────────────

  group('單字練習 VocabLevelScreen', () {
    const copy = (
      standard: ['單字測驗', '選擇級別', '最近練習', '還沒做過分級測驗', '先做一次測驗，幫你找出適合的起始等級'],
      kids: ['單字練習', '選一個關卡', '最近玩過的', '還沒找過你的關卡', '先玩一次，幫你找到適合的關卡'],
    );

    Future<void> pumpVocab(
      WidgetTester tester,
      DisplayMode mode, {
      String? quiz,
      List<String> levels = const ['初級', '中級'],
      List<Map<String, dynamic>> records = const [],
      Size size = const Size(414, 1200),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/levels': _levels(names: levels),
        '/api/me': _me(quiz: quiz),
        '/api/history': _history(records),
      });
      await pumpWithDisplayMode(tester, const VocabLevelScreen(), mode);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 沒做過分級 when 顯示 then 標題、區段、橫幅是兒童版', (tester) async {
      await pumpVocab(tester, DisplayMode.kids);

      _expectCopy(copy, kids: true);
      expect(find.text('還沒有玩過'), findsOneWidget);
      expect(find.text('尚無練習紀錄'), findsNothing);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 沒做過分級 when 顯示 then 維持原文', (
        tester,
      ) async {
        await pumpVocab(tester, mode);

        _expectCopy(copy, kids: false);
        expect(find.text('尚無練習紀錄'), findsOneWidget);
        expect(find.text('還沒有玩過'), findsNothing);
      });
    }

    testWidgets('given 兒童模式 已有建議級別 when 顯示 then 「建議你從 初級 開始」', (tester) async {
      await pumpVocab(tester, DisplayMode.kids, quiz: '初級');

      expect(find.text('建議你從 初級 開始'), findsOneWidget);
      expect(find.text('你的推薦起始等級：初級'), findsNothing);
    });

    testWidgets('given 一般模式 已有建議級別 when 顯示 then 維持「你的推薦起始等級：初級」', (
      tester,
    ) async {
      await pumpVocab(tester, DisplayMode.standard, quiz: '初級');

      expect(find.text('你的推薦起始等級：初級'), findsOneWidget);
      expect(find.text('建議你從 初級 開始'), findsNothing);
    });

    testWidgets('given 兒童模式 沒有級別 when 顯示 then 「現在還沒有關卡喔」', (tester) async {
      await pumpVocab(tester, DisplayMode.kids, levels: const []);

      expect(find.text('現在還沒有關卡喔'), findsOneWidget);
      expect(find.text('目前沒有可學習的級別'), findsNothing);
    });

    testWidgets('given 一般模式 沒有級別 when 顯示 then 「目前沒有可學習的級別」', (tester) async {
      await pumpVocab(tester, DisplayMode.standard, levels: const []);

      expect(find.text('目前沒有可學習的級別'), findsOneWidget);
      expect(find.text('現在還沒有關卡喔'), findsNothing);
    });

    testWidgets('given 兒童模式 有進行中的練習 when 顯示最近練習 then 「做到第 3 題」', (
      tester,
    ) async {
      await pumpVocab(tester, DisplayMode.kids, records: [_historyRecord()]);

      expect(find.textContaining('做到第 3 題'), findsOneWidget);
      expect(find.text('已答 3/10'), findsNothing);
    });

    testWidgets('given 一般模式 有進行中的練習 when 顯示最近練習 then 維持「已答 3/10」', (
      tester,
    ) async {
      await pumpVocab(
        tester,
        DisplayMode.standard,
        records: [_historyRecord()],
      );

      expect(find.text('已答 3/10'), findsOneWidget);
      expect(find.textContaining('做到第'), findsNothing);
    });

    testWidgets('given 兒童模式 載入級別失敗 when 顯示 then 「載入不出來，等一下再試試」', (
      tester,
    ) async {
      usePhoneSurface(tester);
      _installApi({
        '/api/levels': errorResponse('SERVER_ERROR', status: 500),
        '/api/me': _me(),
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const VocabLevelScreen(),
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
      _installApi({
        '/api/levels': errorResponse('SERVER_ERROR', status: 500),
        '/api/me': _me(),
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const VocabLevelScreen(),
        DisplayMode.standard,
      );
      await _settle(tester);

      expect(find.text('載入失敗，請稍後再試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示級別選擇 then 不溢出', (tester) async {
      await pumpVocab(
        tester,
        DisplayMode.kids,
        levels: const ['初級', '中級', '中高級', '高級'],
        records: [_historyRecord()],
        // 高度要放得下整頁，ListView 才會建出最下面的最近練習。
        size: const Size(360, 900),
      );

      expect(find.text('最近玩過的'), findsOneWidget, reason: '確認已是兒童文案');
      expect(find.textContaining('做到第 3 題'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('given 兒童模式 沒做過分級 when 360dp 寬顯示橫幅 then 不溢出', (tester) async {
      await pumpVocab(tester, DisplayMode.kids, size: const Size(360, 640));

      expect(find.text('先玩一次，幫你找到適合的關卡'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── 單字練習（作答與結果） ─────────────────────────────────────────────────

  group('單字練習 LessonCardScreen', () {
    Future<void> pumpLesson(
      WidgetTester tester,
      DisplayMode mode, {
      Map<String, dynamic>? session,
      Object? answer,
      Size size = const Size(414, 1200),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/quiz/start': session ?? _quizSession(),
        '/api/quiz/answer': answer ?? <String, dynamic>{},
        '/api/quiz/submit': {'score': 1, 'total': 1, 'results': <dynamic>[]},
        '/api/history': _history(),
      });
      await pumpWithDisplayMode(
        tester,
        const LessonCardScreen(level: '初級', scope: QuizScope.word),
        mode,
      );
      await _settle(tester);
    }

    Future<void> answerAndFinish(
      WidgetTester tester,
      String finishLabel,
    ) async {
      await _tapText(tester, 'baga');
      await _settle(tester, times: 3);
      await _tapText(tester, finishLabel);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 作答中 then 題卡說明與按鈕是兒童版', (tester) async {
      await pumpLesson(tester, DisplayMode.kids);

      expect(find.text('看一看，找出族語'), findsOneWidget);
      expect(find.text('聽發音'), findsOneWidget);
      await _openRateSheet(tester);
      expect(find.text('說話快慢'), findsOneWidget);
      expect(find.text('做完了 →'), findsOneWidget);
      for (final original in ['看中文 · 選出族語', '播放發音', '語速', '完成測驗 →']) {
        expect(find.text(original), findsNothing, reason: '不該出現原文「$original」');
      }
    });

    testWidgets('given 一般模式 when 作答中 then 維持原文', (tester) async {
      await pumpLesson(tester, DisplayMode.standard);

      expect(find.text('看中文 · 選出族語'), findsOneWidget);
      expect(find.text('播放發音'), findsOneWidget);
      await _openRateSheet(tester);
      expect(find.text('語速'), findsOneWidget);
      expect(find.text('完成測驗 →'), findsOneWidget);
      expect(find.text('聽發音'), findsNothing);
      expect(find.text('做完了 →'), findsNothing);
    });

    testWidgets('given 兒童模式 when 非最後一題 then 按鈕維持「下一題 →」', (tester) async {
      await pumpLesson(
        tester,
        DisplayMode.kids,
        session: _quizSession(questions: 2),
      );

      expect(find.text('下一題 →'), findsOneWidget);
      expect(find.text('做完了 →'), findsNothing);
    });

    testWidgets('given 兒童模式 when 交卷完成 then 結果頁是「初級 完成了！」與兒童版按鈕', (
      tester,
    ) async {
      await pumpLesson(tester, DisplayMode.kids);
      await answerAndFinish(tester, '做完了 →');

      expect(find.text('初級 完成了！'), findsOneWidget);
      expect(find.text('再玩一次'), findsOneWidget);
      expect(find.text('回去 →'), findsOneWidget);
      expect(find.text('看看我答得怎麼樣 →'), findsOneWidget);
      for (final original in ['初級 · 測驗完成', '重新測驗', '返回 →', '查看測驗紀錄 →']) {
        expect(find.text(original), findsNothing, reason: '不該出現原文「$original」');
      }
    });

    testWidgets('given 一般模式 when 交卷完成 then 結果頁維持原文', (tester) async {
      await pumpLesson(tester, DisplayMode.standard);
      await answerAndFinish(tester, '完成測驗 →');

      expect(find.text('初級 · 測驗完成'), findsOneWidget);
      expect(find.text('重新測驗'), findsOneWidget);
      expect(find.text('返回 →'), findsOneWidget);
      expect(find.text('查看測驗紀錄 →'), findsOneWidget);
      expect(find.text('初級 完成了！'), findsNothing);
    });

    testWidgets('given 兒童模式 儲存答案時斷線 when 選答案 then 提示「答案沒有存起來，等一下再試試」', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        DisplayMode.kids,
        answer: http.ClientException('連線中斷'),
      );

      await tester.tap(find.text('baga'));
      await _settle(tester, times: 3);

      expect(_snackText('答案沒有存起來，等一下再試試'), findsOneWidget);
      expect(_snackText('儲存答案失敗，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 儲存答案時斷線 when 選答案 then 提示維持「儲存答案失敗，請稍後再試」', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        DisplayMode.standard,
        answer: http.ClientException('連線中斷'),
      );

      await tester.tap(find.text('baga'));
      await _settle(tester, times: 3);

      expect(_snackText('儲存答案失敗，請稍後再試'), findsOneWidget);
      expect(_snackText('答案沒有存起來，等一下再試試'), findsNothing);
    });

    testWidgets('given 兒童模式 沒有題目 when 開始 then 「這一關還沒有題目，等一下再來看看」', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        DisplayMode.kids,
        session: _quizSession(questions: 0),
      );

      expect(find.text('這一關還沒有題目，等一下再來看看'), findsOneWidget);
      expect(find.text('此級別目前沒有可用的題目，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 沒有題目 when 開始 then 維持原文', (tester) async {
      await pumpLesson(
        tester,
        DisplayMode.standard,
        session: _quizSession(questions: 0),
      );

      expect(find.text('此級別目前沒有可用的題目，請稍後再試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 有未完成的舊練習 when 開始 then 衝突對話框標題是「你有還沒做完的練習」', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        DisplayMode.kids,
        session: _quizSession(conflictingLevel: '中高級'),
      );

      expect(find.text('你有還沒做完的練習'), findsOneWidget);
      expect(find.text('有未完成的測驗'), findsNothing);
    });

    testWidgets('given 一般模式 有未完成的舊測驗 when 開始 then 衝突對話框標題維持原文', (tester) async {
      await pumpLesson(
        tester,
        DisplayMode.standard,
        session: _quizSession(conflictingLevel: '中高級'),
      );

      expect(find.text('有未完成的測驗'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 360dp 寬作答並交卷 then 不溢出', (tester) async {
      await pumpLesson(tester, DisplayMode.kids, size: const Size(360, 640));
      expect(find.text('做完了 →'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await answerAndFinish(tester, '做完了 →');
      expect(find.text('初級 完成了！'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── 作答共用流程 ───────────────────────────────────────────────────────────

  group('作答共用流程 QuizFlowView', () {
    QuizFlowController<String> controller({int questions = 2}) {
      final c = QuizFlowController<String>(
        start: () async => QuizFlowSession(
          sessionId: 's1',
          scope: null,
          conflictingScope: null,
          level: '初級',
          questions: [
            for (var i = 1; i <= questions; i++)
              QuizFlowQuestion(
                id: 'q$i',
                prompt: 'prompt $i',
                audioUrl: 'https://example.com/a.wav',
                options: const [
                  QuizFlowOption(id: 1, text: 'opt-a'),
                  QuizFlowOption(id: 2, text: 'opt-b'),
                ],
              ),
          ],
        ),
        saveAnswer: (_, _, _) async {},
        submit: (_, _) async => 'done',
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> pumpFlow(
      WidgetTester tester,
      DisplayMode mode,
      QuizFlowController<String> c, {
      Size size = const Size(414, 1200),
    }) async {
      usePhoneSurface(tester, size: size);
      await pumpWithDisplayMode(
        tester,
        QuizFlowView(
          controller: c,
          audio: QuizAudio(),
          unitCaption: 'LEVEL · A1',
          unitTitle: '初級單字',
          cardCaption: (_, _) => '選出正確答案',
          onRetry: () async {},
          onConfirm: () async => c.confirmAndNext(),
        ),
        mode,
      );
      await c.load();
      await tester.pump();
    }

    testWidgets('given 兒童模式 最後一題 when 作答 then 按鈕「做完了 →」、播放鍵「聽發音」、轉盤「說話快慢」', (
      tester,
    ) async {
      final c = controller(questions: 1);
      await pumpFlow(tester, DisplayMode.kids, c);

      expect(find.text('做完了 →'), findsOneWidget);
      expect(find.text('聽發音'), findsOneWidget);
      await _openRateSheet(tester);
      expect(find.text('說話快慢'), findsOneWidget);
      expect(find.text('完成測驗 →'), findsNothing);
      expect(find.text('播放發音'), findsNothing);
      expect(find.text('語速'), findsNothing);
    });

    testWidgets('given 一般模式 最後一題 when 作答 then 維持「完成測驗 →」「播放發音」、轉盤「語速」', (
      tester,
    ) async {
      final c = controller(questions: 1);
      await pumpFlow(tester, DisplayMode.standard, c);

      expect(find.text('完成測驗 →'), findsOneWidget);
      expect(find.text('播放發音'), findsOneWidget);
      await _openRateSheet(tester);
      expect(find.text('語速'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 非最後一題 then 「下一題 →」不變', (tester) async {
      final c = controller(questions: 2);
      await pumpFlow(tester, DisplayMode.kids, c);

      expect(find.text('下一題 →'), findsOneWidget);
    });

    testWidgets('given 兒童模式 作答中 when 切到一般模式 then 按鈕文案立即換回原文', (tester) async {
      final c = controller(questions: 1);
      await pumpFlow(tester, DisplayMode.kids, c);
      expect(find.text('做完了 →'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await tester.pump();

      expect(find.text('完成測驗 →'), findsOneWidget);
      expect(find.text('做完了 →'), findsNothing);
    });

    testWidgets('given 兒童模式 when 360dp 寬 then 按鈕列與播放鍵不溢出', (tester) async {
      final c = controller(questions: 1);
      await pumpFlow(tester, DisplayMode.kids, c, size: const Size(360, 640));

      expect(find.text('聽發音'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 未完成測驗衝突對話框 ───────────────────────────────────────────────────

  group('未完成測驗衝突對話框 showQuizConflictDialog', () {
    Future<void> open(
      WidgetTester tester,
      DisplayMode mode, {
      Size size = const Size(414, 900),
    }) async {
      usePhoneSurface(tester, size: size);
      await pumpWithDisplayMode(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showQuizConflictDialog(
                context,
                title: '有未完成的測驗',
                subject: '測驗',
                current: (level: '初級', scope: QuizScope.word),
                wanted: (level: '中高級', scope: QuizScope.word),
              ),
              child: const Text('開啟'),
            ),
          ),
        ),
        mode,
      );
      await _tapText(tester, '開啟');
      await tester.pumpAndSettle();
    }

    testWidgets('given 兒童模式 when 開啟 then 訊息與兩個選項是兒童版', (tester) async {
      await open(tester, DisplayMode.kids);

      expect(find.text('你在「初級・單字」還沒做完，要繼續做，還是改玩「中高級・單字」？'), findsOneWidget);
      expect(find.text('繼續玩「初級・單字」'), findsOneWidget);
      expect(find.text('改玩「中高級・單字」'), findsOneWidget);
      expect(find.text('繼續「初級・單字」測驗'), findsNothing);
      expect(find.text('放棄舊測驗，開始「中高級・單字」'), findsNothing);
    });

    testWidgets('given 兒童模式 when 選改玩 then 再確認「不玩「初級・單字」了嗎？」「剛剛答的題目會不見喔」', (
      tester,
    ) async {
      await open(tester, DisplayMode.kids);

      await _tapText(tester, '改玩「中高級・單字」');
      await tester.pumpAndSettle();

      expect(find.text('不玩「初級・單字」了嗎？'), findsOneWidget);
      expect(find.text('剛剛答的題目會不見喔'), findsOneWidget);
      expect(find.text('改玩「中高級・單字」'), findsOneWidget);
      expect(find.text('先不要'), findsOneWidget);
      expect(find.text('已作答的題目不會保留，確定要放棄嗎？'), findsNothing);
      expect(find.text('取消'), findsNothing);
    });

    testWidgets('given 一般模式 when 開啟並選放棄 then 兩層對話框維持原文', (tester) async {
      await open(tester, DisplayMode.standard);

      expect(
        find.text('你還有未完成的「初級・單字」測驗，要繼續完成，還是放棄它改測「中高級・單字」？'),
        findsOneWidget,
      );
      expect(find.text('繼續「初級・單字」測驗'), findsOneWidget);
      expect(find.text('放棄舊測驗，開始「中高級・單字」'), findsOneWidget);

      await _tapText(tester, '放棄舊測驗，開始「中高級・單字」');
      await tester.pumpAndSettle();

      expect(find.text('放棄「初級・單字」測驗？'), findsOneWidget);
      expect(find.text('已作答的題目不會保留，確定要放棄嗎？'), findsOneWidget);
      expect(find.text('放棄並開始「中高級・單字」'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 320dp 寬開啟並進到確認層 then 不溢出', (tester) async {
      await open(tester, DisplayMode.kids, size: const Size(360, 640));
      expect(find.text('繼續玩「初級・單字」'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await _tapText(tester, '改玩「中高級・單字」');
      await tester.pumpAndSettle();
      expect(find.text('先不要'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // ── 分級測驗 ───────────────────────────────────────────────────────────────

  group('分級測驗作答 QuizPlacementScreen', () {
    Future<void> pumpPlacement(
      WidgetTester tester,
      DisplayMode mode, {
      Object? answer,
      Size size = const Size(414, 1400),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/quiz/placement/start': _quizSession(),
        '/api/quiz/placement/answer': answer ?? <String, dynamic>{},
        '/api/quiz/placement/submit': _placementSubmit(),
      });
      await pumpWithDisplayMode(tester, const QuizPlacementScreen(), mode);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 作答中 then 單元標題與題卡說明是兒童版', (tester) async {
      await pumpPlacement(tester, DisplayMode.kids);

      expect(find.text('從簡單到難都有，看看你該從哪一關開始'), findsOneWidget);
      expect(find.text('選一選'), findsOneWidget);
      expect(find.text('橫跨四個等級，找出最適合你的起點'), findsNothing);
      expect(find.text('選出正確答案'), findsNothing);
    });

    testWidgets('given 一般模式 when 作答中 then 維持原文', (tester) async {
      await pumpPlacement(tester, DisplayMode.standard);

      expect(find.text('橫跨四個等級，找出最適合你的起點'), findsOneWidget);
      expect(find.text('選出正確答案'), findsOneWidget);
      expect(find.text('從簡單到難都有，看看你該從哪一關開始'), findsNothing);
    });

    testWidgets('given 兒童模式 when 交卷 then 結果頁標題「單字關卡挑戰」、「建議你從這關開始」、「一題一題看」', (
      tester,
    ) async {
      await pumpPlacement(tester, DisplayMode.kids);

      await _tapText(tester, 'baga');
      await _settle(tester, times: 3);
      await _tapText(tester, '做完了 →');
      await _settle(tester);

      expect(find.byType(PlacementResultScreen), findsOneWidget);
      expect(find.text('單字關卡挑戰'), findsOneWidget);
      expect(find.text('建議你從這關開始'), findsOneWidget);
      expect(find.text('一題一題看'), findsOneWidget);
      expect(find.text('單字分級測驗'), findsNothing);
    });

    testWidgets('given 一般模式 when 交卷 then 結果頁標題維持「單字分級測驗」', (tester) async {
      await pumpPlacement(tester, DisplayMode.standard);

      await _tapText(tester, 'baga');
      await _settle(tester, times: 3);
      await _tapText(tester, '完成測驗 →');
      await _settle(tester);

      expect(find.byType(PlacementResultScreen), findsOneWidget);
      expect(find.text('單字分級測驗'), findsOneWidget);
      expect(find.text('建議起始等級'), findsOneWidget);
      expect(find.text('逐題詳解'), findsOneWidget);
    });

    testWidgets('given 兒童模式 儲存答案時斷線 when 選答案 then 提示「答案沒有存起來，等一下再試試」', (
      tester,
    ) async {
      await pumpPlacement(
        tester,
        DisplayMode.kids,
        answer: http.ClientException('連線中斷'),
      );

      await tester.tap(find.text('baga'));
      await _settle(tester, times: 3);

      expect(_snackText('答案沒有存起來，等一下再試試'), findsOneWidget);
    });

    testWidgets('given 一般模式 儲存答案時斷線 when 選答案 then 提示維持「儲存答案失敗，請稍後再試」', (
      tester,
    ) async {
      await pumpPlacement(
        tester,
        DisplayMode.standard,
        answer: http.ClientException('連線中斷'),
      );

      await tester.tap(find.text('baga'));
      await _settle(tester, times: 3);

      expect(_snackText('儲存答案失敗，請稍後再試'), findsOneWidget);
    });

    group('已做過（ALREADY_PLACED）', () {
      Future<void> pumpAlreadyPlaced(
        WidgetTester tester,
        DisplayMode mode,
      ) async {
        usePhoneSurface(tester);
        _installApi({
          '/api/quiz/placement/start': errorResponse(
            'ALREADY_PLACED',
            status: 409,
            message: '已完成',
          ),
          '/api/me': _me(quiz: '中級'),
        });
        await pumpWithDisplayMode(tester, const QuizPlacementScreen(), mode);
        await _settle(tester);
      }

      testWidgets('given 兒童模式 when 進入 then 已完成頁標題「單字關卡挑戰」、「完成了！」', (
        tester,
      ) async {
        await pumpAlreadyPlaced(tester, DisplayMode.kids);

        expect(find.byType(PlacementDoneView), findsOneWidget);
        expect(find.text('單字關卡挑戰'), findsOneWidget);
        expect(find.text('完成了！'), findsOneWidget);
        expect(find.text('單字分級測驗'), findsNothing);
      });

      testWidgets('given 一般模式 when 進入 then 已完成頁維持「單字分級測驗」「已完成」', (
        tester,
      ) async {
        await pumpAlreadyPlaced(tester, DisplayMode.standard);

        expect(find.byType(PlacementDoneView), findsOneWidget);
        expect(find.text('單字分級測驗'), findsOneWidget);
        expect(find.text('已完成'), findsOneWidget);
      });
    });

    testWidgets('given 兒童模式 when 360dp 寬作答並交卷 then 不溢出', (tester) async {
      await pumpPlacement(tester, DisplayMode.kids, size: const Size(360, 640));
      expect(find.text('選一選'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await _tapText(tester, 'baga');
      await _settle(tester, times: 3);
      await _tapText(tester, '做完了 →');
      await _settle(tester);
      expect(find.text('單字關卡挑戰'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('聽力分級測驗 ListeningPlacementScreen', () {
    Future<void> pumpListeningPlacement(
      WidgetTester tester,
      DisplayMode mode,
    ) async {
      usePhoneSurface(tester, size: const Size(414, 1400));
      _installApi({
        '/api/listening/placement/start': _listeningPlacementSession(),
        '/api/listening/placement/answer': <String, dynamic>{},
        '/api/listening/placement/submit': _placementSubmit(listening: true),
      });
      await pumpWithDisplayMode(tester, const ListeningPlacementScreen(), mode);
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 作答並交卷 then 結果頁標題是「聽力關卡挑戰」', (tester) async {
      await pumpListeningPlacement(tester, DisplayMode.kids);
      expect(find.text('從簡單到難都有，看看你該從哪一關開始'), findsOneWidget);
      expect(find.text('聽一聽，選出意思'), findsOneWidget);

      await _tapText(tester, '教書');
      await _settle(tester, times: 3);
      await _tapText(tester, '做完了 →');
      await _settle(tester);

      expect(find.byType(PlacementResultScreen), findsOneWidget);
      expect(find.text('聽力關卡挑戰'), findsOneWidget);
      expect(find.text('聽力分級測驗'), findsNothing);
    });

    testWidgets('given 一般模式 when 作答並交卷 then 維持原文', (tester) async {
      await pumpListeningPlacement(tester, DisplayMode.standard);
      expect(find.text('橫跨四個等級，找出最適合你的起點'), findsOneWidget);
      expect(find.text('聆聽 · 選出中文意思'), findsOneWidget);

      await _tapText(tester, '教書');
      await _settle(tester, times: 3);
      await _tapText(tester, '完成測驗 →');
      await _settle(tester);

      expect(find.byType(PlacementResultScreen), findsOneWidget);
      expect(find.text('聽力分級測驗'), findsOneWidget);
    });
  });

  group('分級測驗已完成頁 PlacementDoneScreen', () {
    const copy = (
      standard: ['已完成', '建議起始等級', '分級測驗每個帳號只做一次。建議等級只是參考，你隨時可以手動選擇其他等級開始測驗。'],
      kids: ['完成了！', '建議你從這關開始', '這個挑戰只能玩一次。你也可以自己選別的關卡來玩。'],
    );

    Widget screen() => PlacementDoneScreen(
      title: 'TITLE',
      suggestedLevel: '中級',
      levelOf: (user) => user.quizSuggestedLevel,
    );

    testWidgets('given 兒童模式 when 顯示 then 完成標記、建議等級、說明是兒童版', (tester) async {
      await pumpWithDisplayMode(tester, screen(), DisplayMode.kids);

      _expectCopy(copy, kids: true);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
        await pumpWithDisplayMode(tester, screen(), mode);

        _expectCopy(copy, kids: false);
      });
    }

    testWidgets('given 兒童模式 when 360dp 寬顯示 then 不溢出', (tester) async {
      usePhoneSurface(tester, size: const Size(360, 640));
      await pumpWithDisplayMode(tester, screen(), DisplayMode.kids);

      expect(find.text('完成了！'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  group('分級測驗結果頁 PlacementResultScreen', () {
    const copy = (
      standard: [
        '建議起始等級',
        '這只是建議，你隨時可以手動選擇其他等級開始測驗。',
        '回到學習頁',
        '逐題詳解',
        '答對',
        '答錯',
        '你的作答',
        '（未作答）',
        '正確答案',
      ],
      kids: [
        '建議你從這關開始',
        '你也可以自己選別的關卡來玩。',
        '回去學習',
        '一題一題看',
        '答對了',
        '答錯了',
        '你選的',
        '（沒有選）',
        '正確答案',
      ],
    );

    PlacementResultItem item(
      int order, {
      required bool correct,
      String? yours,
    }) => PlacementResultItem(
      questionId: 'q$order',
      order: order,
      isCorrect: correct,
      yourAnswer: yours == null
          ? null
          : ListeningAnswerRef(optionId: 2, text: yours),
      correctAnswer: const ListeningAnswerRef(optionId: 1, text: '教書'),
      prompt: 'qmpahang',
    );

    // 一題答對、一題答錯、一題沒作答，三種標籤與作答列都出現。
    PlacementResult result() => PlacementResult(
      sessionId: 's1',
      score: 1,
      total: 3,
      resultLevel: '中級',
      completedAt: '2026-09-17T00:00:00Z',
      results: [
        item(1, correct: true, yours: '教書'),
        item(2, correct: false, yours: '唱歌'),
        item(3, correct: false),
      ],
    );

    Widget screen() => PlacementResultScreen(result: result(), title: 'TITLE');

    testWidgets('given 兒童模式 when 顯示 then 建議、按鈕、逐題卡標籤是兒童版', (tester) async {
      usePhoneSurface(tester, size: const Size(414, 1600));
      await pumpWithDisplayMode(tester, screen(), DisplayMode.kids);

      for (final text in copy.kids.where((t) => t != '答對了' && t != '答錯了')) {
        expect(find.text(text), findsWidgets, reason: '兒童模式缺少「$text」');
      }
      expect(find.text('答對了'), findsOneWidget);
      expect(find.text('答錯了'), findsNWidgets(2));
      for (final text in copy.standard.where((t) => !copy.kids.contains(t))) {
        expect(find.text(text), findsNothing, reason: '兒童模式不該出現「$text」');
      }
      expect(find.text('第 1 題'), findsOneWidget, reason: '題號格式不變');
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
        usePhoneSurface(tester, size: const Size(414, 1600));
        await pumpWithDisplayMode(tester, screen(), mode);

        for (final text in copy.standard.where((t) => t != '答錯')) {
          expect(
            find.text(text),
            findsWidgets,
            reason: '${mode.name} 缺少「$text」',
          );
        }
        expect(find.text('答對'), findsOneWidget);
        expect(find.text('答錯'), findsNWidgets(2));
        for (final text in copy.kids.where((t) => !copy.standard.contains(t))) {
          expect(
            find.text(text),
            findsNothing,
            reason: '${mode.name} 不該出現「$text」',
          );
        }
      });
    }

    testWidgets('given 兒童模式 when 360dp 寬顯示長作答 then 不溢出', (tester) async {
      usePhoneSurface(tester, size: const Size(360, 640));
      await pumpWithDisplayMode(
        tester,
        PlacementResultScreen(
          result: PlacementResult(
            sessionId: 's1',
            score: 0,
            total: 1,
            resultLevel: '中高級',
            completedAt: '2026-09-17T00:00:00Z',
            results: [
              PlacementResultItem(
                questionId: 'q1',
                order: 1,
                isCorrect: false,
                yourAnswer: const ListeningAnswerRef(
                  optionId: 2,
                  text: '他喜歡唱太魯閣族的歌',
                ),
                correctAnswer: const ListeningAnswerRef(
                  optionId: 1,
                  text: '他會說太魯閣族語',
                ),
                prompt: 'mkla kari Truku ka hiya',
              ),
            ],
          ),
          title: '單字關卡挑戰',
        ),
        DisplayMode.kids,
      );

      expect(find.text('你選的'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });
}
