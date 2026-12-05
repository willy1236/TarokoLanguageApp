// T-05 驗收測試：測驗紀錄與最近練習看得到每筆的範圍。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-05 的驗收條件與預設清單。
// 詳解頁一律從列表點進去，同時驗呼叫端有把 scope_label 帶過去。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_mode_screen.dart';
import 'package:flutter_application_1/screens/learn/vocab_level_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

/// 後端給的標籤用畫面其他地方不會出現的字串，確認顯示的是 `scope_label` 本身。
const _quizLabel = '範圍甲';
const _listeningLabel = '範圍乙';
const _modeLabel = '聽單字選中文';

Map<String, dynamic> _quizRecord({String status = 'completed'}) =>
    historyRecordJson(
      status: status,
      level: '紀錄一',
      scope: 'word',
      scopeLabel: _quizLabel,
    );

/// 舊版 App 開的聽力紀錄仍帶 mode／mode_label，不再顯示。
Map<String, dynamic> _listeningRecord({String status = 'completed'}) => {
  ...historyRecordJson(
    type: 'listening',
    status: status,
    level: '紀錄二',
    scope: 'sentence',
    scopeLabel: _listeningLabel,
    sessionId: 'session-2',
  ),
  'mode': 'word_to_zh',
  'mode_label': _modeLabel,
};

Map<String, Object> _routes(List<Map<String, dynamic>> records) => {
  '/api/history': historyJson(records),
  '/api/levels': {
    'levels': [levelJson('初級', 100, 100)],
  },
  '/api/me': meJson(),
  '/api/history/quiz/session-1': {
    'session_id': 'session-1',
    'scope': 'word',
    'score': 0,
    'total': 0,
    'completed_at': '2026-09-17T11:16:07.670Z',
    'results': <Object>[],
  },
  '/api/history/listening/session-2': {
    'session_id': 'session-2',
    'mode': 'word_to_zh',
    'scope': 'sentence',
    'score': 0,
    'total': 0,
    'completed_at': '2026-09-17T11:16:07.670Z',
    'results': <Object>[],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen,
    List<Map<String, dynamic>> records, {
    DisplayMode mode = DisplayMode.standard,
    Size size = const Size(414, 1800),
  }) async {
    usePhoneSurface(tester, size: size);
    installRecordingApi(_routes(records));
    await pumpWithDisplayMode(tester, screen, mode);
    await settle(tester);
  }

  for (final mode in DisplayMode.values) {
    testWidgets('given ${mode.name} 模式 when 看測驗紀錄 then 每筆顯示 scope_label、'
        '不顯示 mode_label', (tester) async {
      await pumpScreen(tester, const HistoryScreen(), [
        _quizRecord(),
        _listeningRecord(),
      ], mode: mode);

      expect(find.text(_quizLabel), findsOneWidget);
      expect(find.text(_listeningLabel), findsOneWidget);
      expect(find.text(_modeLabel), findsNothing);
    });

    testWidgets('given ${mode.name} 模式 when 看聽力頁最近練習 then 顯示 scope_label、'
        '不顯示 mode_label', (tester) async {
      await pumpScreen(tester, const ListeningModeScreen(), [
        _listeningRecord(),
      ], mode: mode);

      expect(find.text(_listeningLabel), findsOneWidget);
      expect(find.text(_modeLabel), findsNothing);
    });

    testWidgets('given ${mode.name} 模式 when 看單字頁最近練習 then 顯示 scope_label', (
      tester,
    ) async {
      await pumpScreen(tester, const VocabLevelScreen(), [
        _quizRecord(),
      ], mode: mode);

      expect(find.text(_quizLabel), findsOneWidget);
    });
  }

  for (final c in [
    (
      from: '測驗紀錄',
      screen: const HistoryScreen() as Widget,
      record: _quizRecord(),
      level: '紀錄一',
      standard: '紀錄一 · 單字學習測驗 · $_quizLabel',
      kids: '紀錄一 · 單字練習 · $_quizLabel',
    ),
    (
      from: '單字頁最近練習',
      screen: const VocabLevelScreen() as Widget,
      record: _quizRecord(),
      level: '紀錄一',
      standard: '紀錄一 · 單字學習測驗 · $_quizLabel',
      kids: '紀錄一 · 單字練習 · $_quizLabel',
    ),
    (
      from: '測驗紀錄',
      screen: const HistoryScreen() as Widget,
      record: _listeningRecord(),
      level: '紀錄二',
      standard: '紀錄二 · 聽力測驗 · $_listeningLabel',
      kids: '紀錄二 · 聽力練習 · $_listeningLabel',
    ),
    (
      from: '聽力頁最近練習',
      screen: const ListeningModeScreen() as Widget,
      record: _listeningRecord(),
      level: '紀錄二',
      standard: '紀錄二 · 聽力測驗 · $_listeningLabel',
      kids: '紀錄二 · 聽力練習 · $_listeningLabel',
    ),
  ]) {
    for (final mode in DisplayMode.values) {
      final title = mode == DisplayMode.kids ? c.kids : c.standard;
      testWidgets('given ${mode.name} 模式 when 從${c.from}開詳解 then 標題「$title」', (
        tester,
      ) async {
        await pumpScreen(tester, c.screen, [c.record], mode: mode);

        await tapText(tester, c.level);

        expect(find.text(title), findsOneWidget);
      });
    }
  }

  for (final c in [
    (name: '測驗紀錄', screen: const HistoryScreen() as Widget),
    (name: '聽力頁最近練習', screen: const ListeningModeScreen() as Widget),
    (name: '單字頁最近練習', screen: const VocabLevelScreen() as Widget),
  ]) {
    testWidgets('given 兒童模式 360px 長範圍標籤、進行中 when 看${c.name} then '
        '徽章顯示且不溢出', (tester) async {
      final record = {
        ...(c.name == '單字頁最近練習'
            ? _quizRecord(status: 'in_progress')
            : _listeningRecord(status: 'in_progress')),
        'scope': 'mixed',
        'scope_label': '單字和句子混合練習',
        'answered_count': 12,
        'total_questions': 20,
      };

      await pumpScreen(
        tester,
        c.screen,
        [record],
        mode: DisplayMode.kids,
        size: const Size(360, 2000),
      );

      expect(find.text('單字和句子混合練習'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
