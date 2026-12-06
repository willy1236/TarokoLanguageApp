// T-02 驗收測試：使用者能選範圍做聽力測驗，每題看得到要選中文還是族語。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-02 的驗收條件、介面與預設清單。
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/listening_models.dart';
import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_mode_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_quiz_screen.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_adapters.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/listening_service.dart';
import 'package:flutter_application_1/shared/widgets/confirm_dialog.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

const _imageUrl = 'https://storage.googleapis.com/truku-media/學習詞表/圖片/0456.jpg';
const _longTruku =
    'Embiyax su hug? Ini ku klaun ka endaan mu shiga, mqaras ku balay.';
const _longZh = '你好嗎？我不知道昨天自己走過哪些地方，但是我今天真的非常非常開心。';

Map<String, dynamic> _question(
  int n, {
  String itemType = 'word',
  String answerLang = 'zh',
  String? imageUrl,
  List<String> options = const ['狗', '貓'],
}) => {
  'question_id': 'lq$n',
  'order': n,
  'item_type': itemType,
  'answer_lang': answerLang,
  'prompt_audio_url': 'https://example.com/b.wav',
  'image_url': imageUrl,
  'selected_option_id': null,
  'options': [
    for (var i = 0; i < options.length; i++)
      {'option_id': i + 1, 'text': options[i]},
  ],
};

Map<String, dynamic> _session({
  String sessionId = 'ls1',
  String level = '初級',
  String scope = 'word',
  String? conflictingLevel,
  String? conflictingScope,
  List<Map<String, dynamic>>? questions,
}) {
  final list = questions ?? [_question(1)];
  return {
    'session_id': sessionId,
    'mode': null,
    'level': level,
    'scope': scope,
    'resumed': conflictingLevel != null || conflictingScope != null,
    'conflicting_level': conflictingLevel,
    'conflicting_scope': conflictingScope,
    'total_questions': list.length,
    'questions': list,
  };
}

/// [text] 所在元件祖先 `Opacity` 的合成不透明度；停用樣式要比可開始者淡。
double _opacityOf(WidgetTester tester, String text) => tester
    .widgetList<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
    )
    .fold(1, (value, widget) => value * widget.opacity);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  group('model 與 service', () {
    test('given mode: null 的開始回應 when 解析 then 讀到範圍、衝突範圍與題目新欄位', () {
      final session = ListeningSession.fromJson(
        _session(
          scope: 'mixed',
          conflictingScope: 'word',
          questions: [
            _question(1, imageUrl: _imageUrl),
            _question(2, itemType: 'sentence', answerLang: 'truku'),
          ],
        ),
      );

      expect(session.mode, isNull);
      expect(session.scope, QuizScope.mixed);
      expect(session.conflictingScope, QuizScope.word);
      expect(session.questions[0].isSentence, isFalse);
      expect(session.questions[0].imageUrl, _imageUrl);
      expect(session.questions[0].answerLang, ListeningAnswerLang.zh);
      expect(session.questions[1].isSentence, isTrue);
      expect(session.questions[1].imageUrl, isNull);
      expect(session.questions[1].answerLang, ListeningAnswerLang.truku);

      final flow = listeningQuestionsToFlow(session.questions);
      expect(flow[0].imageUrl, _imageUrl);
      expect(flow[0].isSentence, isFalse);
      expect(flow[1].isSentence, isTrue);
    });

    test('given 缺值或未知的欄位 when 解析 then answerLang 當 zh、範圍當 word', () {
      final json = _session(
        questions: [
          _question(1)..remove('answer_lang'),
          _question(2, answerLang: 'en'),
        ],
      )..remove('scope');

      final session = ListeningSession.fromJson(json);

      expect(session.scope, QuizScope.word);
      expect(session.conflictingScope, isNull);
      expect(
        session.questions.map((q) => q.answerLang),
        everyElement(ListeningAnswerLang.zh),
      );
    });

    test('given level 與 scope when startListening then body 不含 mode', () async {
      final calls = installRecordingApi({'/api/listening/start': _session()});

      await ListeningService.startListening('中級', QuizScope.sentence);

      expect(bodiesOf(calls, '/api/listening/start'), [
        {'level': '中級', 'scope': 'sentence'},
      ]);
    });
  });

  group('聽力測驗頁', () {
    // 初級：只有單字夠；中級：只有句子夠。
    final levels = {
      'levels': [levelJson('初級', 100, 5), levelJson('中級', 3, 100)],
    };

    Future<List<ApiCall>> pumpMode(
      WidgetTester tester, {
      DisplayMode mode = DisplayMode.standard,
      Map<String, dynamic>? start,
    }) async {
      usePhoneSurface(tester, size: const Size(414, 1800));
      final calls = installRecordingApi({
        '/api/levels': levels,
        '/api/me': meJson(),
        '/api/history': historyJson(),
        '/api/listening/start': start ?? _session(),
      });
      await pumpWithDisplayMode(tester, const ListeningModeScreen(), mode);
      await settle(tester);
      return calls;
    }

    const wordCard = '聽單字，每題選中文或族語';
    const sentenceCard = '聽句子，每題選中文或族語';
    const mixedCard = '單字和句子各 5 題';

    testWidgets('given 聽力頁 when 顯示 then 三張範圍卡取代模式卡', (tester) async {
      await pumpMode(tester);

      for (final text in [
        '選擇範圍',
        '單字',
        '句子',
        '單字＋句子',
        wordCard,
        sentenceCard,
        mixedCard,
      ]) {
        expect(find.text(text), findsOneWidget, reason: '缺少「$text」');
      }
      for (final text in ['選擇模式', '詞彙聽力．聽音辨義', '詞彙聽力．聽音辨詞', '句子聽力．聽音辨義']) {
        expect(find.text(text), findsNothing, reason: '不該出現「$text」');
      }
    });

    testWidgets('given 兒童模式 when 顯示 then 範圍卡副標是兒童版', (tester) async {
      await pumpMode(tester, mode: DisplayMode.kids);

      for (final text in [
        '想練什麼？',
        '單字',
        '句子',
        '單字＋句子',
        '聽一聽，選出意思或族語',
        '聽一句族語，選出意思或原句',
        '單字和句子都有',
      ]) {
        expect(find.text(text), findsOneWidget, reason: '缺少「$text」');
      }
      for (final text in ['你想怎麼玩？', '聽一聽，選一選', '聽一聽，找一找', '聽句子，選意思']) {
        expect(find.text(text), findsNothing, reason: '不該出現「$text」');
      }
    });

    testWidgets('given 預設範圍 when 只選等級就開始 then 送 {level, scope: word}', (
      tester,
    ) async {
      final calls = await pumpMode(tester);

      await tapText(tester, '初級');
      await tapText(tester, '開始測驗');

      expect(bodiesOf(calls, '/api/listening/start'), [
        {'level': '初級', 'scope': 'word'},
      ]);
      final screen = tester.widget<ListeningQuizScreen>(
        find.byType(ListeningQuizScreen),
      );
      expect(screen.level, '初級');
      expect(screen.scope, QuizScope.word);
      expect(find.text('狗'), findsOneWidget, reason: 'mode: null 應正常進入作答');
      expect(tester.takeException(), isNull);
    });

    for (final c in [
      (card: sentenceCard, scope: 'sentence'),
      (card: mixedCard, scope: 'mixed'),
    ]) {
      testWidgets('given 選 ${c.scope} 範圍卡 when 開始 then 送該範圍', (tester) async {
        final calls = await pumpMode(
          tester,
          start: _session(level: '中級', scope: c.scope),
        );

        await tapText(tester, c.card);
        await tapText(tester, '中級');
        await tapText(tester, '開始測驗');

        expect(bodiesOf(calls, '/api/listening/start'), [
          {'level': '中級', 'scope': c.scope},
        ]);
      });
    }

    testWidgets('given 等級在目前範圍題庫不足 when 點該 chip 再開始 then 停用樣式、'
        '沒有點擊語意、沒有選到、不開始', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final calls = await pumpMode(tester);

        expect(_opacityOf(tester, '中級'), lessThan(_opacityOf(tester, '初級')));
        bool tappable(String level) => tester
            .getSemantics(find.text(level))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap);
        expect(tappable('初級'), isTrue);
        expect(tappable('中級'), isFalse);
        await tapText(tester, '中級');
        await tapText(tester, '開始測驗');

        expect(find.byType(ListeningQuizScreen), findsNothing);
        expect(bodiesOf(calls, '/api/listening/start'), isEmpty);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('given 已選等級 when 切到它題庫不足的範圍 then 已選等級被清掉', (tester) async {
      final calls = await pumpMode(tester);
      await tapText(tester, '初級');

      await tapText(tester, sentenceCard);
      await tapText(tester, '開始測驗');
      expect(bodiesOf(calls, '/api/listening/start'), isEmpty);

      await tapText(tester, wordCard);
      await tapText(tester, '開始測驗');
      expect(
        bodiesOf(calls, '/api/listening/start'),
        isEmpty,
        reason: '切回原範圍不該自動恢復已清掉的等級',
      );

      await tapText(tester, '初級');
      await tapText(tester, '開始測驗');
      expect(bodiesOf(calls, '/api/listening/start'), [
        {'level': '初級', 'scope': 'word'},
      ]);
    });
  });

  group('作答', () {
    Future<List<ApiCall>> pumpQuiz(
      WidgetTester tester, {
      required Object start,
      QuizScope scope = QuizScope.word,
      String level = '初級',
      DisplayMode mode = DisplayMode.standard,
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      final calls = installRecordingApi({
        '/api/listening/start': start,
        '/api/listening/answer': {'saved': true},
        '/api/listening/abandon': {'ok': true, 'abandoned_level': '初級'},
      });
      await pumpWithDisplayMode(
        tester,
        ListeningQuizScreen(level: level, scope: scope),
        mode,
      );
      await settle(tester);
      return calls;
    }

    testWidgets('given 題目有 image_url when 作答 then 題卡顯示插圖、高度不超過 160', (
      tester,
    ) async {
      await withImageResponse(tester, 200, () async {
        await pumpQuiz(
          tester,
          start: _session(questions: [_question(1, imageUrl: _imageUrl)]),
        );
        await loadImages(tester);

        expect(networkImage(_imageUrl), findsOneWidget);
        final height = tester.getSize(networkImage(_imageUrl)).height;
        expect(height, greaterThan(0));
        expect(height, lessThanOrEqualTo(160));
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('given 精簡模式 360px 句子題長句選項 when 作答 then 不溢出、不截字', (
      tester,
    ) async {
      await pumpQuiz(
        tester,
        mode: DisplayMode.senior,
        size: const Size(360, 640),
        scope: QuizScope.sentence,
        start: _session(
          scope: 'sentence',
          questions: [
            _question(
              1,
              itemType: 'sentence',
              answerLang: 'truku',
              options: const [_longTruku, _longZh],
            ),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expectFullyShown(tester, _longTruku, 360);
      expectFullyShown(tester, _longZh, 360);
    });

    for (final c in [
      (
        mode: DisplayMode.standard,
        zh: '聆聽 · 選出中文意思',
        truku: '聆聽 · 選出聽到的族語',
        old: '聆聽 · 選出正確答案',
      ),
      (
        mode: DisplayMode.senior,
        zh: '聆聽 · 選出中文意思',
        truku: '聆聽 · 選出聽到的族語',
        old: '聆聽 · 選出正確答案',
      ),
      (
        mode: DisplayMode.kids,
        zh: '聽一聽，選出意思',
        truku: '聽一聽，找出你聽到的',
        old: '聽一聽，選一選',
      ),
    ]) {
      testWidgets(
        'given ${c.mode.name} 模式 zh 與 truku 題 when 逐題作答 then 題卡說明各自不同',
        (tester) async {
          await pumpQuiz(
            tester,
            mode: c.mode,
            start: _session(
              questions: [
                _question(1),
                _question(
                  2,
                  answerLang: 'truku',
                  options: const ['huling', 'ngiyaw'],
                ),
              ],
            ),
          );
          expect(find.text(c.zh), findsOneWidget);
          expect(find.text(c.truku), findsNothing);
          expect(find.text(c.old), findsNothing);

          await tapText(tester, '狗');
          await tapText(tester, '下一題 →');

          expect(find.text(c.truku), findsOneWidget);
          expect(find.text(c.zh), findsNothing);
        },
      );
    }

    testWidgets('given conflicting_scope when 開始 then 跳對話框，放棄後以想要的等級與範圍重開', (
      tester,
    ) async {
      final calls = await pumpQuiz(
        tester,
        scope: QuizScope.sentence,
        start: [
          _session(sessionId: 'old', conflictingScope: 'sentence'),
          _session(sessionId: 'new', scope: 'sentence'),
        ],
      );

      expect(
        find.text('你還有未完成的「初級・單字」聽力測驗，要繼續完成，還是放棄它改測「初級・句子」？'),
        findsOneWidget,
      );

      await tapText(tester, '放棄舊測驗，開始「初級・句子」');
      await tapOne(tester, find.textContaining('放棄並開始'), '放棄並開始');

      expect(bodiesOf(calls, '/api/listening/abandon'), [
        {'session_id': 'old'},
      ]);
      expect(bodiesOf(calls, '/api/listening/start'), [
        {'level': '初級', 'scope': 'sentence'},
        {'level': '初級', 'scope': 'sentence'},
      ]);
      expect(find.byType(AppDialog), findsNothing);
    });
  });

  for (final mode in [DisplayMode.standard, DisplayMode.kids]) {
    testWidgets('given ${mode.name} 模式 沒有 mode 的進行中聽力紀錄 when 點它 then '
        '以該筆 level、scope 續接', (tester) async {
      usePhoneSurface(tester, size: const Size(414, 1200));
      final calls = installRecordingApi({
        '/api/history': historyJson([
          historyRecordJson(
            type: 'listening',
            status: 'in_progress',
            level: '中級',
            scope: 'mixed',
            scopeLabel: '單字＋句子',
          ),
        ]),
        '/api/listening/start': _session(level: '中級', scope: 'mixed'),
      });
      await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
      await settle(tester);

      await tapText(tester, '中級');

      expect(bodiesOf(calls, '/api/listening/start'), [
        {'level': '中級', 'scope': 'mixed'},
      ]);
      expect(find.byType(ListeningQuizScreen), findsOneWidget);
      expect(find.byType(SnackBar, skipOffstage: false), findsNothing);
      expect(find.byType(AppDialog), findsNothing);
    });
  }
}
