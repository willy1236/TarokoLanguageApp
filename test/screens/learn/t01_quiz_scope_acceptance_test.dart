// T-01 驗收測試：使用者能選範圍做閱讀測驗，句子題與單字插圖正確顯示。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-01 的驗收條件、介面與預設清單。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/screens/learn/lesson_card_screen.dart';
import 'package:flutter_application_1/screens/learn/quiz_scope_level_picker.dart';
import 'package:flutter_application_1/screens/learn/vocab_level_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

Map<String, dynamic> _question(
  int n, {
  String itemType = 'word',
  String direction = 'zh_to_truku',
  String prompt = '狗',
  String? imageUrl,
  List<String> options = const ['huling', 'ngiyaw'],
}) => {
  'question_id': 'q$n',
  'order': n,
  'item_type': itemType,
  'direction': direction,
  'prompt': prompt,
  'prompt_audio_url': direction == 'truku_to_zh'
      ? 'https://example.com/a.wav'
      : null,
  'image_url': imageUrl,
  'selected_option_id': null,
  'options': [
    for (var i = 0; i < options.length; i++)
      {'option_id': i + 1, 'text': options[i]},
  ],
};

Map<String, dynamic> _session({
  String sessionId = 's1',
  String level = '初級',
  String scope = 'word',
  String? conflictingLevel,
  String? conflictingScope,
  List<Map<String, dynamic>>? questions,
}) {
  final list = questions ?? [_question(1)];
  return {
    'session_id': sessionId,
    'level': level,
    'scope': scope,
    'resumed': conflictingLevel != null || conflictingScope != null,
    'conflicting_level': conflictingLevel,
    'conflicting_scope': conflictingScope,
    'total_questions': list.length,
    'questions': list,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  group('單字測驗頁', () {
    // 初級：只有單字夠；中級：只有句子夠；中高級：兩類相加 9；高級：兩類相加 10。
    final levels = {
      'levels': [
        levelJson('初級', 100, 5),
        levelJson('中級', 3, 100),
        levelJson('中高級', 4, 5),
        levelJson('高級', 4, 6),
      ],
    };

    Future<List<ApiCall>> pumpLevels(
      WidgetTester tester, {
      DisplayMode mode = DisplayMode.standard,
      Object? start,
    }) async {
      usePhoneSurface(tester, size: const Size(414, 1800));
      final calls = installRecordingApi({
        '/api/levels': levels,
        '/api/me': meJson(),
        '/api/history': historyJson(),
        '/api/quiz/start': start ?? _session(),
      });
      await pumpWithDisplayMode(tester, const VocabLevelScreen(), mode);
      await settle(tester);
      return calls;
    }

    Finder pill(String label) => find.widgetWithText(QuizScopeCard, label);

    /// 選級別膠囊後按「開始測驗」，對應單字頁的開始流程。
    Future<void> chooseAndStart(WidgetTester tester, String level) async {
      await tapText(tester, level);
      await tapText(tester, '開始測驗');
    }

    testWidgets('given 選「句子」 when 點可開始的等級 then 送 {level, scope: sentence}', (
      tester,
    ) async {
      final calls = await pumpLevels(
        tester,
        start: _session(level: '中級', scope: 'sentence'),
      );

      await tapOne(tester, pill('句子'), '句子');
      await chooseAndStart(tester, '中級');

      expect(bodiesOf(calls, '/api/quiz/start'), [
        {'level': '中級', 'scope': 'sentence'},
      ]);
      final screen = tester.widget<LessonCardScreen>(
        find.byType(LessonCardScreen),
      );
      expect(screen.level, '中級');
      expect(screen.scope, QuizScope.sentence);
    });
  });
}
