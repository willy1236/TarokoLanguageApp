// T-04 驗收測試：測驗紀錄（列表、單字與聽力詳細頁、題目卡與回報問題對話框）在三種顯示模式下的
// 文案，與兒童文案 360dp 不溢出。文案依 docs/tickets/2026-12-01_兒童模式_文案對照.md
// 「練習紀錄」「通用錯誤」段，其餘出現在這四個檔案的字串依文案範圍規則一併換成兒童版。
// 一般與精簡模式維持改版前的原文。
import 'package:audioplayers/audioplayers.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/screens/history/history_review_card.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/screens/history/listening_history_detail_screen.dart';
import 'package:flutter_application_1/screens/history/quiz_history_detail_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_quiz_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/shared/widgets/filter_pill.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

// ── 共用 fixture ──────────────────────────────────────────────────────────────

Map<String, dynamic> _record(
  int n, {
  String type = 'quiz',
  String status = 'completed',
  int answered = 10,
  String? mode,
  String? scope,
}) => {
  'type': type,
  'type_label': type == 'quiz' ? '單字學習' : '聽力測驗',
  'session_id': 'session-$n',
  'status': status,
  'status_label': status == 'completed' ? '已完成' : '進行中',
  'level': '紀錄 $n',
  'mode': ?mode,
  'scope': ?scope,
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

Map<String, dynamic> _wordDetail() => {
  'type': 'word',
  'id': 1,
  'truku': 'baga',
  'zh': '孩童',
  'en': 'child',
  'level': '初級',
  'audio_url': 'https://example.com/word.wav',
  'explanation': null,
};

Map<String, dynamic> _quizDetail() => {
  'session_id': 'session-1',
  'score': 1,
  'total': 2,
  'completed_at': '2026-09-17T11:16:07.670Z',
  'results': [
    {
      'question_id': 'q1',
      'order': 1,
      'direction': 'zh_to_truku',
      'prompt': '孩童',
      'is_correct': true,
      'your_answer': {'option_id': 1, 'text': 'baga'},
      'correct_answer': {'option_id': 1, 'text': 'baga'},
      'audio_url': 'https://example.com/word.wav',
      'detail': _wordDetail(),
    },
    {
      'question_id': 'q2',
      'order': 2,
      'direction': 'zh_to_truku',
      'prompt': '蹲坐',
      'is_correct': false,
      'your_answer': {'option_id': 2, 'text': 'laqi'},
      'correct_answer': {'option_id': 3, 'text': 'mksa'},
      'audio_url': 'https://example.com/word.wav',
      'detail': _wordDetail(),
    },
  ],
};

Map<String, dynamic> _listeningDetail() => {
  'session_id': 'session-1',
  'mode': null,
  'scope': 'word',
  'score': 0,
  'total': 1,
  'completed_at': '2026-09-17T11:16:07.670Z',
  'results': [
    {
      'question_id': 'lq1',
      'order': 1,
      'item_type': 'word',
      'answer_lang': 'zh',
      'image_url': null,
      'prompt_audio_url': 'https://example.com/prompt.wav',
      'is_correct': false,
      'your_answer': {'option_id': 2, 'text': '唱歌'},
      'correct_answer': {'option_id': 1, 'text': '教書'},
      'detail': {
        'type': 'word',
        'id': 1,
        'truku': 'qmpahang',
        'zh': '教書',
        'level': '初級',
        'audio_url': 'https://example.com/word.wav',
        'explanation': null,
        'image_url': null,
      },
    },
  ],
};

/// 依 request path 分派假回應。值是 [Exception] 時丟出去（非 ApiException 的錯誤），
/// 是 [http.Response] 時原樣回，其餘當 JSON body 回 200。
void _installApi(
  Map<String, Object?> routes, {
  void Function(http.Request request)? onRequest,
}) {
  ApiClient.httpClient = MockClient((request) async {
    onRequest?.call(request);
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

/// 先確認要點的目標剛好一個，失敗時停在斷言而不是 tap 的內部錯誤。
Future<void> _tap(WidgetTester tester, Finder finder, String what) async {
  expect(finder, findsOneWidget, reason: '找不到要點的「$what」');
  await tester.tap(finder);
}

/// SnackBar 的文字在測試裡被判為 offstage，要關掉預設的 offstage 過濾才找得到。
Finder _snackText(String text) => find.text(text, skipOffstage: false);

Finder _pill(String label) => find.widgetWithText(FilterPill, label);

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

  // ── 紀錄列表 ───────────────────────────────────────────────────────────────

  group('紀錄列表 HistoryScreen', () {
    Future<void> pumpHistory(
      WidgetTester tester,
      DisplayMode mode, {
      Object? response,
      List<Map<String, dynamic>> records = const [],
      void Function(http.Request request)? onRequest,
      Size size = const Size(414, 1000),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/history': response ?? _history(records),
      }, onRequest: onRequest);
      await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
      await _settle(tester);
    }

    group('空狀態', () {
      const copy = (
        standard: ['測驗紀錄', '目前沒有測驗紀錄', '完成測驗或練習後，紀錄會出現在這裡。'],
        kids: ['我的練習', '還沒有練習', '做完練習，就會出現在這裡'],
      );

      testWidgets('given 兒童模式 沒有紀錄 when 顯示 then 標題與空狀態是兒童版', (tester) async {
        await pumpHistory(tester, DisplayMode.kids);

        _expectCopy(copy, kids: true);
      });

      for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
        testWidgets('given ${mode.name} 模式 沒有紀錄 when 顯示 then 維持原文', (
          tester,
        ) async {
          await pumpHistory(tester, mode);

          _expectCopy(copy, kids: false);
        });
      }
    });

    group('篩選 pill', () {
      testWidgets('given 兒童模式 when 顯示 then 篩選是「全部／單字／聽力」', (tester) async {
        await pumpHistory(tester, DisplayMode.kids, records: [_record(1)]);

        expect(_pill('全部'), findsOneWidget);
        expect(_pill('單字'), findsOneWidget);
        expect(_pill('聽力'), findsOneWidget);
        expect(_pill('單字學習'), findsNothing);
        expect(_pill('聽力測驗'), findsNothing);
      });

      for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
        testWidgets('given ${mode.name} 模式 when 顯示 then 篩選維持「全部／單字學習／聽力測驗」', (
          tester,
        ) async {
          await pumpHistory(tester, mode, records: [_record(1)]);

          expect(_pill('全部'), findsOneWidget);
          expect(_pill('單字學習'), findsOneWidget);
          expect(_pill('聽力測驗'), findsOneWidget);
          expect(_pill('單字'), findsNothing);
          expect(_pill('聽力'), findsNothing);
        });
      }

      testWidgets('given 兒童模式 when 按「聽力」pill then 仍以 type=listening 重新載入', (
        tester,
      ) async {
        final requests = <Map<String, String>>[];
        await pumpHistory(
          tester,
          DisplayMode.kids,
          records: [_record(1)],
          onRequest: (r) => requests.add(r.url.queryParameters),
        );

        await _tap(tester, _pill('聽力'), '聽力');
        await _settle(tester);

        expect(requests.last['type'], 'listening');
      });

      testWidgets('given 兒童模式 when 按「單字」pill then 仍以 type=quiz 重新載入', (
        tester,
      ) async {
        final requests = <Map<String, String>>[];
        await pumpHistory(
          tester,
          DisplayMode.kids,
          records: [_record(1)],
          onRequest: (r) => requests.add(r.url.queryParameters),
        );

        await _tap(tester, _pill('單字'), '單字');
        await _settle(tester);

        expect(requests.last['type'], 'quiz');
      });
    });

    testWidgets('given 兒童模式 when 切到一般模式 then 標題與篩選立即換回原文', (tester) async {
      await pumpHistory(tester, DisplayMode.kids, records: [_record(1)]);
      expect(find.text('我的練習'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await _settle(tester, times: 3);

      expect(find.text('測驗紀錄'), findsOneWidget);
      expect(_pill('單字學習'), findsOneWidget);
      expect(_pill('聽力測驗'), findsOneWidget);
      expect(find.text('我的練習'), findsNothing);
    });

    testWidgets('given 兒童模式 有進行中的紀錄 when 顯示列表 then 「做到第 3 題」', (tester) async {
      await pumpHistory(
        tester,
        DisplayMode.kids,
        records: [_record(1, status: 'in_progress', answered: 3)],
      );

      expect(find.textContaining('做到第 3 題'), findsOneWidget);
      expect(find.text('已答 3/10'), findsNothing);
    });

    testWidgets('given 一般模式 有進行中的紀錄 when 顯示列表 then 維持「已答 3/10」', (
      tester,
    ) async {
      await pumpHistory(
        tester,
        DisplayMode.standard,
        records: [_record(1, status: 'in_progress', answered: 3)],
      );

      expect(find.text('已答 3/10'), findsOneWidget);
      expect(find.textContaining('做到第'), findsNothing);
    });

    for (final mode in DisplayMode.values) {
      testWidgets('given ${mode.name} 模式 沒有 mode 的進行中聽力紀錄 when 點擊 then '
          '以該筆範圍續接', (tester) async {
        usePhoneSurface(tester, size: const Size(414, 1000));
        final starts = <Object?>[];
        _installApi(
          {
            '/api/history': _history([
              _record(
                1,
                type: 'listening',
                status: 'in_progress',
                scope: 'sentence',
              ),
            ]),
            '/api/listening/start': <String, dynamic>{
              'session_id': 'ls1',
              'level': '紀錄 1',
              'scope': 'sentence',
              'questions': <Object>[],
            },
          },
          onRequest: (request) {
            if (request.url.path == '/api/listening/start') {
              starts.add(jsonDecode(request.body));
            }
          },
        );
        await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
        await _settle(tester);

        await _tap(tester, find.text('紀錄 1'), '紀錄 1');
        await _settle(tester);

        expect(starts, [
          {'level': '紀錄 1', 'scope': 'sentence'},
        ]);
        expect(find.byType(ListeningQuizScreen), findsOneWidget);
        expect(find.byType(SnackBar, skipOffstage: false), findsNothing);
      });
    }

    testWidgets('given 兒童模式 載入失敗 when 顯示 then 「載入不出來，等一下再試試」', (tester) async {
      await pumpHistory(
        tester,
        DisplayMode.kids,
        response: http.ClientException('連線中斷'),
      );

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
      expect(find.text('載入失敗，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 載入失敗 when 顯示 then 維持「載入失敗，請稍後再試」', (tester) async {
      await pumpHistory(
        tester,
        DisplayMode.standard,
        response: http.ClientException('連線中斷'),
      );

      expect(find.text('載入失敗，請稍後再試'), findsOneWidget);
      expect(find.text('載入不出來，等一下再試試'), findsNothing);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示有紀錄的列表 then 不溢出', (tester) async {
      await pumpHistory(
        tester,
        DisplayMode.kids,
        records: [
          _record(1, status: 'in_progress', answered: 3),
          _record(2, type: 'listening', mode: 'word_to_zh'),
        ],
        size: const Size(360, 640),
      );

      expect(_pill('單字'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示空狀態 then 不溢出', (tester) async {
      await pumpHistory(tester, DisplayMode.kids, size: const Size(360, 640));

      expect(find.text('還沒有練習'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 單字練習詳細頁 ─────────────────────────────────────────────────────────

  group('單字練習詳細頁 QuizHistoryDetailScreen', () {
    Future<void> pumpQuizDetail(
      WidgetTester tester,
      DisplayMode mode, {
      Object? response,
      Size size = const Size(414, 2200),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({'/api/history/quiz/session-1': response ?? _quizDetail()});
      await pumpWithDisplayMode(
        tester,
        const QuizHistoryDetailScreen(
          sessionId: 'session-1',
          level: '初級',
          scopeLabel: null,
        ),
        mode,
      );
      await _settle(tester);
    }

    testWidgets('given 兒童模式 when 顯示 then 標題「初級 · 單字練習」、題目卡是兒童版', (
      tester,
    ) async {
      await pumpQuizDetail(tester, DisplayMode.kids);

      expect(find.text('初級 · 單字練習'), findsOneWidget);
      expect(find.text('初級 · 單字學習測驗'), findsNothing);
      expect(find.text('答對了'), findsOneWidget);
      expect(find.text('答錯了'), findsOneWidget);
      expect(find.text('你選的'), findsNWidgets(2));
      expect(find.text('這題怪怪的'), findsNWidgets(2));
      expect(find.text('答對'), findsNothing);
      expect(find.text('回報問題'), findsNothing);
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
        await pumpQuizDetail(tester, mode);

        expect(find.text('初級 · 單字學習測驗'), findsOneWidget);
        expect(find.text('答對'), findsOneWidget);
        expect(find.text('答錯'), findsOneWidget);
        expect(find.text('你的作答'), findsNWidgets(2));
        expect(find.text('回報問題'), findsNWidgets(2));
        expect(find.text('初級 · 單字練習'), findsNothing);
        expect(find.text('這題怪怪的'), findsNothing);
      });
    }

    testWidgets('given 兒童模式 找不到紀錄 when 顯示 then 「找不到這次練習」', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.kids,
        response: errorResponse(
          'SESSION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      expect(find.text('找不到這次練習'), findsOneWidget);
      expect(find.text('找不到此測驗紀錄'), findsNothing);
    });

    testWidgets('given 一般模式 找不到紀錄 when 顯示 then 維持原文', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.standard,
        response: errorResponse(
          'SESSION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      expect(find.text('找不到此測驗紀錄'), findsOneWidget);
    });

    testWidgets('given 兒童模式 練習還沒做完 when 顯示 then 「這次練習還沒做完，回「我的練習」繼續玩」', (
      tester,
    ) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.kids,
        response: errorResponse(
          'SESSION_NOT_COMPLETED',
          status: 409,
          message: '後端訊息',
        ),
      );

      expect(find.text('這次練習還沒做完，回「我的練習」繼續玩'), findsOneWidget);
      expect(find.text('此測驗仍進行中，請至測驗紀錄續接'), findsNothing);
    });

    testWidgets('given 一般模式 測驗還沒做完 when 顯示 then 維持原文', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.standard,
        response: errorResponse(
          'SESSION_NOT_COMPLETED',
          status: 409,
          message: '後端訊息',
        ),
      );

      expect(find.text('此測驗仍進行中，請至測驗紀錄續接'), findsOneWidget);
    });

    testWidgets('given 兒童模式 載入失敗 when 顯示 then 「載入不出來，等一下再試試」', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.kids,
        response: http.ClientException('連線中斷'),
      );

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
      expect(find.text('載入失敗，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 載入失敗 when 顯示 then 維持「載入失敗，請稍後再試」', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.standard,
        response: http.ClientException('連線中斷'),
      );

      expect(find.text('載入失敗，請稍後再試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示 then 不溢出', (tester) async {
      await pumpQuizDetail(
        tester,
        DisplayMode.kids,
        size: const Size(360, 640),
      );

      expect(find.text('初級 · 單字練習'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 聽力練習詳細頁 ─────────────────────────────────────────────────────────

  group('聽力練習詳細頁 ListeningHistoryDetailScreen', () {
    Future<void> pumpListeningDetail(
      WidgetTester tester,
      DisplayMode mode, {
      String? scopeLabel,
      Object? response,
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/history/listening/session-1': response ?? _listeningDetail(),
      });
      await pumpWithDisplayMode(
        tester,
        ListeningHistoryDetailScreen(
          sessionId: 'session-1',
          level: '初級',
          scopeLabel: scopeLabel,
        ),
        mode,
      );
      await _settle(tester);
    }

    testWidgets('given 兒童模式 沒有 scopeLabel when 顯示 then 標題是「初級 · 聽力練習」', (
      tester,
    ) async {
      await pumpListeningDetail(tester, DisplayMode.kids);

      expect(find.text('初級 · 聽力練習'), findsOneWidget);
      expect(find.text('初級 · 聽力測驗'), findsNothing);
    });

    testWidgets('given 一般模式 沒有 scopeLabel when 顯示 then 標題是「初級 · 聽力測驗」', (
      tester,
    ) async {
      await pumpListeningDetail(tester, DisplayMode.standard);

      expect(find.text('初級 · 聽力測驗'), findsOneWidget);
      expect(find.text('初級 · 聽力練習'), findsNothing);
    });

    testWidgets('given 兒童模式 有 scopeLabel when 顯示 then 標題帶後端的範圍', (
      tester,
    ) async {
      await pumpListeningDetail(tester, DisplayMode.kids, scopeLabel: '單字');

      expect(find.text('初級 · 聽力練習 · 單字'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 顯示 then 題目卡是兒童版', (tester) async {
      await pumpListeningDetail(tester, DisplayMode.kids);

      expect(find.text('答錯了'), findsOneWidget);
      expect(find.text('你選的'), findsOneWidget);
      expect(find.text('題目的聲音'), findsOneWidget);
      expect(find.text('正確的念法'), findsOneWidget);
      expect(find.text('這題怪怪的'), findsOneWidget);
      for (final original in ['答錯', '你的作答', '原題發音', '標準發音', '回報問題']) {
        expect(find.text(original), findsNothing, reason: '不該出現原文「$original」');
      }
    });

    for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
      testWidgets('given ${mode.name} 模式 when 顯示 then 題目卡維持原文', (tester) async {
        await pumpListeningDetail(tester, mode);

        expect(find.text('答錯'), findsOneWidget);
        expect(find.text('你的作答'), findsOneWidget);
        expect(find.text('原題發音'), findsOneWidget);
        expect(find.text('標準發音'), findsOneWidget);
        expect(find.text('回報問題'), findsOneWidget);
        expect(find.text('答錯了'), findsNothing);
        expect(find.text('題目的聲音'), findsNothing);
      });
    }

    testWidgets('given 兒童模式 找不到紀錄 when 顯示 then 「找不到這次練習」', (tester) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.kids,
        response: errorResponse(
          'SESSION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      expect(find.text('找不到這次練習'), findsOneWidget);
    });

    testWidgets('given 一般模式 找不到紀錄 when 顯示 then 維持原文', (tester) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.standard,
        response: errorResponse(
          'SESSION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      expect(find.text('找不到此測驗紀錄'), findsOneWidget);
    });

    testWidgets('given 兒童模式 練習還沒做完 when 顯示 then 「這次練習還沒做完，回「我的練習」繼續玩」', (
      tester,
    ) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.kids,
        response: errorResponse(
          'SESSION_NOT_COMPLETED',
          status: 409,
          message: '後端訊息',
        ),
      );

      expect(find.text('這次練習還沒做完，回「我的練習」繼續玩'), findsOneWidget);
    });

    testWidgets('given 一般模式 測驗還沒做完 when 顯示 then 維持原文', (tester) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.standard,
        response: errorResponse(
          'SESSION_NOT_COMPLETED',
          status: 409,
          message: '後端訊息',
        ),
      );

      expect(find.text('此測驗仍進行中，請至測驗紀錄續接'), findsOneWidget);
    });

    testWidgets('given 兒童模式 載入失敗 when 顯示 then 「載入不出來，等一下再試試」', (tester) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.kids,
        response: http.ClientException('連線中斷'),
      );

      expect(find.text('載入不出來，等一下再試試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示 then 不溢出', (tester) async {
      await pumpListeningDetail(
        tester,
        DisplayMode.kids,
        size: const Size(360, 640),
      );

      expect(find.text('初級 · 聽力練習'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  // ── 題目卡與回報問題 ───────────────────────────────────────────────────────

  group('題目卡 ReviewCard', () {
    Widget card({
      bool isCorrect = false,
      String? promptAudioUrl = 'https://example.com/prompt.wav',
      String? detailAudioUrl = 'https://example.com/word.wav',
      String yourAnswer = '唱歌',
      String correctAnswer = '教書',
    }) => Scaffold(
      body: SingleChildScrollView(
        child: ReviewCard(
          order: 1,
          promptText: 'embiyax su hug?',
          promptAudioUrl: promptAudioUrl,
          isCorrect: isCorrect,
          yourAnswerText: yourAnswer,
          correctAnswerText: correctAnswer,
          detailTitle: 'embiyax su hug?',
          detailSubtitle: '你好嗎？',
          explanation: null,
          detailAudioUrl: detailAudioUrl,
          // 不 dispose：測試環境的 audioplayers channel 是假的，dispose 會等不到回應而卡住。
          player: AudioPlayer(),
          sessionId: 'session-1',
          questionId: 'q1',
          questionType: 'quiz',
        ),
      ),
    );

    Future<void> pumpCard(
      WidgetTester tester,
      DisplayMode mode, {
      Widget? child,
      Size size = const Size(414, 1200),
    }) async {
      usePhoneSurface(tester, size: size);
      await pumpWithDisplayMode(tester, child ?? card(), mode);
    }

    group('答錯的題目', () {
      const copy = (
        standard: ['第 1 題', '答錯', '你的作答', '正確答案', '原題發音', '標準發音', '回報問題'],
        kids: ['第 1 題', '答錯了', '你選的', '正確答案', '題目的聲音', '正確的念法', '這題怪怪的'],
      );

      testWidgets('given 兒童模式 when 顯示 then 標籤、作答列、發音鍵、回報鈕是兒童版', (tester) async {
        await pumpCard(tester, DisplayMode.kids);

        _expectCopy(copy, kids: true);
      });

      for (final mode in [DisplayMode.standard, DisplayMode.senior]) {
        testWidgets('given ${mode.name} 模式 when 顯示 then 維持原文', (tester) async {
          await pumpCard(tester, mode);

          _expectCopy(copy, kids: false);
        });
      }
    });

    testWidgets('given 兒童模式 答對的題目 when 顯示 then 標籤「答對了」且沒有「正確答案」列', (
      tester,
    ) async {
      await pumpCard(
        tester,
        DisplayMode.kids,
        child: card(isCorrect: true, yourAnswer: '教書'),
      );

      expect(find.text('答對了'), findsOneWidget);
      expect(find.text('答對'), findsNothing);
      expect(find.text('你選的'), findsOneWidget);
      expect(find.text('正確答案'), findsNothing);
    });

    testWidgets('given 一般模式 答對的題目 when 顯示 then 維持「答對」', (tester) async {
      await pumpCard(
        tester,
        DisplayMode.standard,
        child: card(isCorrect: true, yourAnswer: '教書'),
      );

      expect(find.text('答對'), findsOneWidget);
      expect(find.text('答對了'), findsNothing);
    });

    testWidgets('given 兒童模式 when 切到一般模式 then 題目卡文案立即換回原文', (tester) async {
      await pumpCard(tester, DisplayMode.kids);
      expect(find.text('這題怪怪的'), findsOneWidget);

      await displayModeController.setMode(DisplayMode.standard);
      await tester.pump();

      expect(find.text('回報問題'), findsOneWidget);
      expect(find.text('這題怪怪的'), findsNothing);
    });

    testWidgets('given 兒童模式 when 360dp 寬顯示長作答 then 不溢出', (tester) async {
      await pumpCard(
        tester,
        DisplayMode.kids,
        child: card(
          yourAnswer: '他喜歡唱太魯閣族的歌也喜歡跳舞',
          correctAnswer: '他會說太魯閣族語也會唱歌',
        ),
        size: const Size(360, 640),
      );

      expect(find.text('題目的聲音'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);
    });
  });

  group('回報問題對話框', () {
    const sheetCopy = (
      standard: ['請說明題目或答案哪裡有誤，我們會再確認。', '例如：正確答案有誤、發音與題目不符', '送出回報'],
      kids: ['哪裡怪怪的？告訴我們', '例如：答案不對、聲音跟題目不一樣', '送出'],
    );

    Future<void> openSheet(
      WidgetTester tester,
      DisplayMode mode, {
      Object? report,
      Size size = const Size(414, 1000),
      void Function(http.Request request)? onRequest,
    }) async {
      usePhoneSurface(tester, size: size);
      _installApi({
        '/api/history/report': report ?? <String, dynamic>{},
      }, onRequest: onRequest);
      await pumpWithDisplayMode(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: ReviewCard(
              order: 1,
              promptText: 'embiyax su hug?',
              promptAudioUrl: null,
              isCorrect: false,
              yourAnswerText: '唱歌',
              correctAnswerText: '教書',
              detailTitle: 'embiyax su hug?',
              detailSubtitle: null,
              explanation: null,
              detailAudioUrl: null,
              player: AudioPlayer(),
              sessionId: 'session-1',
              questionId: 'q1',
              questionType: 'quiz',
            ),
          ),
        ),
        mode,
      );
      final label = mode == DisplayMode.kids ? '這題怪怪的' : '回報問題';
      await _tap(tester, find.text(label), label);
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester, String label) async {
      await tester.enterText(find.byType(TextField), '答案怪怪的');
      await tester.pump();
      await _tap(tester, find.text(label), label);
      await tester.pumpAndSettle();
    }

    testWidgets('given 兒童模式 when 開啟 then 標題、說明、提示、送出鈕是兒童版', (tester) async {
      await openSheet(tester, DisplayMode.kids);

      // 標題與題目卡上的按鈕同字，開著時各有一個。
      expect(find.text('這題怪怪的'), findsNWidgets(2));
      for (final text in sheetCopy.kids) {
        expect(find.text(text), findsOneWidget, reason: '兒童模式缺少「$text」');
      }
      for (final original in [...sheetCopy.standard, '回報問題']) {
        expect(find.text(original), findsNothing, reason: '不該出現原文「$original」');
      }
    });

    testWidgets('given 一般模式 when 開啟 then 維持原文', (tester) async {
      await openSheet(tester, DisplayMode.standard);

      expect(find.text('回報問題'), findsNWidgets(2));
      for (final text in sheetCopy.standard) {
        expect(find.text(text), findsOneWidget, reason: '一般模式缺少「$text」');
      }
      for (final kids in [...sheetCopy.kids, '這題怪怪的']) {
        expect(find.text(kids), findsNothing, reason: '不該出現兒童版「$kids」');
      }
    });

    testWidgets('given 兒童模式 when 送出成功 then 提示「謝謝你告訴我們！」且仍送出 message', (
      tester,
    ) async {
      String? sent;
      await openSheet(
        tester,
        DisplayMode.kids,
        onRequest: (r) => sent = r.body,
      );

      await submit(tester, '送出');

      expect(sent, contains('答案怪怪的'));
      expect(_snackText('謝謝你告訴我們！'), findsOneWidget);
      expect(_snackText('已送出回報，感謝您的協助'), findsNothing);
    });

    testWidgets('given 一般模式 when 送出成功 then 提示維持「已送出回報，感謝您的協助」', (tester) async {
      await openSheet(tester, DisplayMode.standard);

      await submit(tester, '送出回報');

      expect(_snackText('已送出回報，感謝您的協助'), findsOneWidget);
      expect(_snackText('謝謝你告訴我們！'), findsNothing);
    });

    testWidgets('given 兒童模式 題目不存在 when 送出 then 提示「找不到這一題」', (tester) async {
      await openSheet(
        tester,
        DisplayMode.kids,
        report: errorResponse(
          'QUESTION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      await submit(tester, '送出');

      expect(_snackText('找不到這一題'), findsOneWidget);
      expect(_snackText('找不到此題目，可能資料已異動'), findsNothing);
    });

    testWidgets('given 一般模式 題目不存在 when 送出 then 維持「找不到此題目，可能資料已異動」', (
      tester,
    ) async {
      await openSheet(
        tester,
        DisplayMode.standard,
        report: errorResponse(
          'QUESTION_NOT_FOUND',
          status: 404,
          message: '後端訊息',
        ),
      );

      await submit(tester, '送出回報');

      expect(_snackText('找不到此題目，可能資料已異動'), findsOneWidget);
    });

    testWidgets('given 兒童模式 送出時斷線 when 送出 then 提示「沒有送出去，等一下再試試」', (
      tester,
    ) async {
      await openSheet(
        tester,
        DisplayMode.kids,
        report: http.ClientException('連線中斷'),
      );

      await submit(tester, '送出');

      expect(_snackText('沒有送出去，等一下再試試'), findsOneWidget);
      expect(_snackText('回報失敗，請稍後再試'), findsNothing);
    });

    testWidgets('given 一般模式 送出時斷線 when 送出 then 維持「回報失敗，請稍後再試」', (tester) async {
      await openSheet(
        tester,
        DisplayMode.standard,
        report: http.ClientException('連線中斷'),
      );

      await submit(tester, '送出回報');

      expect(_snackText('回報失敗，請稍後再試'), findsOneWidget);
    });

    testWidgets('given 兒童模式 其他後端錯誤 when 送出 then 仍顯示後端訊息、不改寫', (tester) async {
      await openSheet(
        tester,
        DisplayMode.kids,
        report: errorResponse('RATE_LIMITED', status: 400, message: '後端說的話'),
      );

      await submit(tester, '送出');

      expect(_snackText('後端說的話'), findsOneWidget);
    });

    testWidgets('given 兒童模式 when 360dp 寬開啟對話框並送出失敗 then 不溢出', (tester) async {
      await openSheet(
        tester,
        DisplayMode.kids,
        report: http.ClientException('連線中斷'),
        size: const Size(360, 640),
      );
      expect(find.text('哪裡怪怪的？告訴我們'), findsOneWidget, reason: '確認已是兒童文案');
      expect(tester.takeException(), isNull);

      await submit(tester, '送出');
      expect(_snackText('沒有送出去，等一下再試試'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
