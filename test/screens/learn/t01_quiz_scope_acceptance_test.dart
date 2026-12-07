// T-01 驗收測試：使用者能選範圍做閱讀測驗，句子題與單字插圖正確顯示。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-01 的驗收條件、介面與預設清單。
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/history_models.dart';
import 'package:flutter_application_1/models/level_info.dart';
import 'package:flutter_application_1/models/quiz_models.dart';
import 'package:flutter_application_1/models/quiz_scope.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/screens/learn/lesson_card_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_placement_screen.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_flow_adapters.dart';
import 'package:flutter_application_1/screens/learn/quiz_flow/quiz_scope_label.dart';
import 'package:flutter_application_1/screens/learn/quiz_scope_level_picker.dart';
import 'package:flutter_application_1/screens/learn/quiz_placement_screen.dart';
import 'package:flutter_application_1/screens/learn/vocab_level_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';
import 'package:flutter_application_1/services/learn_service.dart';
import 'package:flutter_application_1/shared/widgets/async_state_view.dart';
import 'package:flutter_application_1/shared/widgets/confirm_dialog.dart';
import 'package:flutter_application_1/shared/widgets/truku_painters.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

const _imageUrl = 'https://storage.googleapis.com/truku-media/學習詞表/圖片/0123.jpg';
const _longPrompt =
    'Embiyax su hug? Ini ku klaun ka endaan mu shiga, mqaras ku balay.';
const _longOption = '你好嗎？我不知道昨天自己走過哪些地方，但是我今天真的非常非常開心。';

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

  group('QuizScope 與 model', () {
    test('given 三種範圍 when 取 apiValue then 是 word／sentence／mixed', () {
      expect(QuizScope.values.map((s) => s.apiValue), [
        'word',
        'sentence',
        'mixed',
      ]);
    });

    test('given null 或未知值 when fromApi then 回 word', () {
      expect(QuizScope.fromApi('sentence'), QuizScope.sentence);
      expect(QuizScope.fromApi('mixed'), QuizScope.mixed);
      expect(QuizScope.fromApi(null), QuizScope.word);
      expect(QuizScope.fromApi('essay'), QuizScope.word);
    });

    test('given null 或未知值 when tryParse then 回 null', () {
      expect(QuizScope.tryParse('word'), QuizScope.word);
      expect(QuizScope.tryParse('mixed'), QuizScope.mixed);
      expect(QuizScope.tryParse(null), isNull);
      expect(QuizScope.tryParse('essay'), isNull);
    });

    test('given 缺 available_sentences when 解析 LevelInfo then 句子數是 0', () {
      final level = LevelInfo.fromJson({'code': '初級', 'available_words': 12});

      expect(level.sentenceCount, 0);
      expect(LevelInfo.fromJson(levelJson('初級', 1, 1222)).sentenceCount, 1222);
    });

    for (final c in [
      (words: 10, sentences: 9, word: true, sentence: false, mixed: true),
      (words: 9, sentences: 10, word: false, sentence: true, mixed: true),
      (words: 4, sentences: 6, word: false, sentence: false, mixed: true),
      (words: 4, sentences: 5, word: false, sentence: false, mixed: false),
    ]) {
      test('given 單字 ${c.words}、句子 ${c.sentences} when canStart then '
          '單字 ${c.word}、句子 ${c.sentence}、混合 ${c.mixed}', () {
        final level = LevelInfo.fromJson(levelJson('初級', c.words, c.sentences));

        expect(level.canStart(QuizScope.word), c.word);
        expect(level.canStart(QuizScope.sentence), c.sentence);
        expect(level.canStart(QuizScope.mixed), c.mixed);
      });
    }

    test('given 開始回應帶新欄位 when 解析 then 讀到範圍、衝突範圍、題型與插圖', () {
      final session = QuizSession.fromJson(
        _session(
          scope: 'mixed',
          conflictingScope: 'sentence',
          questions: [
            _question(1, imageUrl: _imageUrl),
            _question(2, itemType: 'sentence'),
          ],
        ),
      );

      expect(session.scope, QuizScope.mixed);
      expect(session.conflictingScope, QuizScope.sentence);
      expect(session.questions[0].isSentence, isFalse);
      expect(session.questions[0].imageUrl, _imageUrl);
      expect(session.questions[1].isSentence, isTrue);
      expect(session.questions[1].imageUrl, isNull);

      final flow = quizQuestionsToFlow(session.questions);
      expect(flow[0].imageUrl, _imageUrl);
      expect(flow[0].isSentence, isFalse);
      expect(flow[1].imageUrl, isNull);
      expect(flow[1].isSentence, isTrue);
    });

    test('given 舊格式開始回應 when 解析 then 範圍是 word、沒有衝突範圍', () {
      final session = QuizSession.fromJson({
        'session_id': 's1',
        'level': '初級',
        'questions': [
          {
            'question_id': 'q1',
            'order': 1,
            'direction': 'zh_to_truku',
            'prompt': '狗',
            'options': <Object>[],
          },
        ],
      });

      expect(session.scope, QuizScope.word);
      expect(session.conflictingScope, isNull);
      expect(session.questions.single.isSentence, isFalse);
      expect(session.questions.single.imageUrl, isNull);
    });

    test('given 紀錄帶 scope 與 scope_label when 解析 HistoryRecord then 讀得到', () {
      final record = HistoryRecord.fromJson(
        historyRecordJson(scope: 'mixed', scopeLabel: '單字＋句子'),
      );

      expect(record.scope, QuizScope.mixed);
      expect(record.scopeLabel, '單字＋句子');
    });

    test(
      'given level 與 scope when LearnService.startQuiz then body 只有這兩個欄位',
      () async {
        final calls = installRecordingApi({'/api/quiz/start': _session()});

        await LearnService.startQuiz('中級', QuizScope.mixed);

        expect(bodiesOf(calls, '/api/quiz/start'), [
          {'level': '中級', 'scope': 'mixed'},
        ]);
      },
    );

    for (final mode in DisplayMode.values) {
      testWidgets('given ${mode.name} 模式 when quizScopeLabel then '
          '單字／句子／單字＋句子', (tester) async {
        late List<String> labels;
        await pumpWithDisplayMode(
          tester,
          Builder(
            builder: (context) {
              labels = [
                for (final s in QuizScope.values) quizScopeLabel(context, s),
              ];
              return const SizedBox();
            },
          ),
          mode,
        );

        expect(labels, ['單字', '句子', '單字＋句子']);
      });
    }
  });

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

    bool pillSelected(WidgetTester tester, String label) =>
        tester.widget<QuizScopeCard>(pill(label)).selected;

    /// 選級別膠囊後按「開始測驗」，對應單字頁的開始流程。
    Future<void> chooseAndStart(WidgetTester tester, String level) async {
      await tapText(tester, level);
      await tapText(tester, '開始測驗');
    }

    testWidgets('given 單字測驗頁 when 進頁 then 範圍三選一在「選擇級別」上方、預設「單字」', (
      tester,
    ) async {
      await pumpLevels(tester);

      expect(find.text('選擇範圍'), findsOneWidget);
      expect(pill('單字'), findsOneWidget);
      expect(pill('句子'), findsOneWidget);
      expect(pill('單字＋句子'), findsOneWidget);
      expect(pillSelected(tester, '單字'), isTrue);
      expect(pillSelected(tester, '句子'), isFalse);
      expect(pillSelected(tester, '單字＋句子'), isFalse);
      expect(
        tester.getTopLeft(pill('單字')).dy,
        lessThan(tester.getTopLeft(find.text('選擇級別')).dy),
      );
    });

    testWidgets('given 兒童模式 when 進頁 then 區塊標題「想練什麼？」、選項同名', (tester) async {
      await pumpLevels(tester, mode: DisplayMode.kids);

      expect(find.text('想練什麼？'), findsOneWidget);
      expect(find.text('選擇範圍'), findsNothing);
      expect(pill('單字'), findsOneWidget);
      expect(pill('句子'), findsOneWidget);
      expect(pill('單字＋句子'), findsOneWidget);
    });

    testWidgets('given 切換範圍 when 看級別膠囊下方 then 只顯示選中級別、數量文字跟著範圍', (
      tester,
    ) async {
      await pumpLevels(tester);
      expect(find.textContaining('個單字'), findsNothing);

      await tapText(tester, '初級');
      expect(find.text('100 個單字'), findsOneWidget);

      await tapOne(tester, pill('單字＋句子'), '單字＋句子');
      expect(find.text('100 個單字・5 個句子'), findsOneWidget);

      await tapOne(tester, pill('句子'), '句子');
      await tapText(tester, '中級');
      expect(find.text('100 個句子'), findsOneWidget);
      expect(find.text('100 個單字'), findsNothing);
    });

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

    testWidgets('given 沒切範圍 when 點等級 then 送 scope: word', (tester) async {
      final calls = await pumpLevels(tester);

      await chooseAndStart(tester, '初級');

      expect(bodiesOf(calls, '/api/quiz/start'), [
        {'level': '初級', 'scope': 'word'},
      ]);
    });

    for (final c in [
      (pill: '單字', level: '中級', startable: '初級'),
      (pill: '句子', level: '初級', startable: '中級'),
      (pill: '單字＋句子', level: '中高級', startable: '高級'),
    ]) {
      testWidgets('given 範圍「${c.pill}」「${c.level}」題庫不足 when 點該列 then 不開始、'
          '停用樣式、沒有提示、沒有點擊語意', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final calls = await pumpLevels(tester);
          await tapOne(tester, pill(c.pill), c.pill);

          expect(
            _opacityOf(tester, c.level),
            lessThan(_opacityOf(tester, c.startable)),
          );
          expect(
            tester
                .getSemantics(find.text(c.level))
                .getSemanticsData()
                .hasAction(SemanticsAction.tap),
            isFalse,
          );
          await tapText(tester, c.level);
          await tapText(tester, '開始測驗');

          expect(find.byType(LessonCardScreen), findsNothing);
          expect(bodiesOf(calls, '/api/quiz/start'), isEmpty);
          expect(find.byType(SnackBar), findsNothing);
          expect(find.byType(AppDialog), findsNothing);
        } finally {
          handle.dispose();
        }
      });
    }

    testWidgets('given 混合範圍兩類相加 10 when 點該列 then 開始', (tester) async {
      final calls = await pumpLevels(
        tester,
        start: _session(level: '高級', scope: 'mixed'),
      );

      await tapOne(tester, pill('單字＋句子'), '單字＋句子');
      await chooseAndStart(tester, '高級');

      expect(bodiesOf(calls, '/api/quiz/start'), [
        {'level': '高級', 'scope': 'mixed'},
      ]);
    });

    testWidgets('given 開始回 409 NOT_ENOUGH_QUESTIONS when 開始 then 錯誤畫面、可返回', (
      tester,
    ) async {
      await pumpLevels(
        tester,
        start: errorResponse(
          'NOT_ENOUGH_QUESTIONS',
          status: 409,
          message: '這個級別的題目不足',
        ),
      );

      await chooseAndStart(tester, '初級');
      expect(find.byType(TrukuErrorView), findsOneWidget);
      expect(find.text('這個級別的題目不足'), findsOneWidget);

      await tapOne(
        tester,
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BackArrowPainter,
        ),
        '返回箭頭',
      );
      expect(find.byType(LessonCardScreen), findsNothing);
      expect(find.byType(VocabLevelScreen), findsOneWidget);
    });
  });

  group('作答題卡', () {
    Future<void> pumpLesson(
      WidgetTester tester, {
      required Map<String, dynamic> session,
      DisplayMode mode = DisplayMode.standard,
      Size size = const Size(414, 1600),
    }) async {
      usePhoneSurface(tester, size: size);
      installRecordingApi({
        '/api/quiz/start': session,
        '/api/quiz/answer': {'saved': true},
      });
      await pumpWithDisplayMode(
        tester,
        const LessonCardScreen(level: '初級', scope: QuizScope.word),
        mode,
      );
      await settle(tester);
    }

    testWidgets('given 題目有 image_url when 作答 then 插圖在題幹上方、寬度撐滿、高度不超過 160', (
      tester,
    ) async {
      await withImageResponse(tester, 200, () async {
        await pumpLesson(
          tester,
          session: _session(questions: [_question(1, imageUrl: _imageUrl)]),
        );
        await loadImages(tester);

        final image = networkImage(_imageUrl);
        expect(image, findsOneWidget);
        final rect = tester.getRect(image);
        expect(rect.height, greaterThan(0));
        expect(rect.height, lessThanOrEqualTo(160));
        // 414 寬扣掉頁面與題卡左右內距後是 326。
        expect(rect.width, greaterThanOrEqualTo(300));
        expect(
          rect.bottom,
          lessThanOrEqualTo(tester.getRect(find.text('狗')).top),
        );
        expect(
          rect.top,
          greaterThan(tester.getRect(find.text('看中文 · 選出族語')).top),
        );
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('given image_url 是 null when 作答 then 沒有插圖', (tester) async {
      await pumpLesson(tester, session: _session());

      expect(find.text('狗'), findsOneWidget);
      expect(anyNetworkImage, findsNothing);
    });

    testWidgets('given 插圖載入失敗 when 作答 then 不留空白框、不報錯', (tester) async {
      await pumpLesson(tester, session: _session());
      final promptTopWithoutImage = tester.getTopLeft(find.text('狗')).dy;
      await tester.pumpWidget(const SizedBox());

      await withImageResponse(tester, 404, () async {
        await pumpLesson(
          tester,
          session: _session(questions: [_question(1, imageUrl: _imageUrl)]),
        );
        await loadImages(tester);

        expect(tester.takeException(), isNull);
        expect(networkImage(_imageUrl), findsOneWidget, reason: '應該有嘗試載入插圖');
        expect(tester.getSize(networkImage(_imageUrl)).height, 0);
        // 容許插圖外的間距，不容許保留一塊插圖大小的空白。
        expect(
          tester.getTopLeft(find.text('狗')).dy - promptTopWithoutImage,
          lessThan(40),
        );
      });
    });

    testWidgets('given 精簡模式 360px 句子題與長句選項 when 作答兩個方向 then 不溢出、不截字', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        mode: DisplayMode.senior,
        size: const Size(360, 640),
        session: _session(
          scope: 'sentence',
          questions: [
            _question(
              1,
              itemType: 'sentence',
              direction: 'truku_to_zh',
              prompt: _longPrompt,
              options: const [_longOption, '你要去哪裡？'],
            ),
            _question(
              2,
              itemType: 'sentence',
              prompt: _longOption,
              options: const [_longPrompt, 'Musa su inu?'],
            ),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expectFullyShown(tester, _longPrompt, 360);
      expectFullyShown(tester, _longOption, 360);

      await tapText(tester, _longOption);
      await tapText(tester, '下一題 →');

      expect(tester.takeException(), isNull);
      expectFullyShown(tester, _longOption, 360);
      expectFullyShown(tester, _longPrompt, 360);
    });

    testWidgets('given 單字題與句子題 when 比較題幹 then 句子題字級較小', (tester) async {
      await pumpLesson(
        tester,
        session: _session(
          scope: 'mixed',
          questions: [
            _question(
              1,
              direction: 'truku_to_zh',
              prompt: 'huling',
              options: const ['狗', '貓'],
            ),
            _question(
              2,
              itemType: 'sentence',
              direction: 'truku_to_zh',
              prompt: _longPrompt,
              options: const ['你好嗎？', '你要去哪裡？'],
            ),
          ],
        ),
      );
      final wordSize = tester
          .widget<Text>(find.text('huling'))
          .style!
          .fontSize!;

      await tapText(tester, '貓');
      await tapText(tester, '下一題 →');

      final sentence = tester.widget<Text>(find.text(_longPrompt));
      expect(sentence.style!.fontSize!, lessThan(wordSize));
    });

    for (final c in [
      (
        mode: DisplayMode.standard,
        toZh: '看族語 · 選出中文意思',
        toTruku: '看中文 · 選出族語',
        old: '聆聽 · 選出正確答案',
      ),
      (
        mode: DisplayMode.senior,
        toZh: '看族語 · 選出中文意思',
        toTruku: '看中文 · 選出族語',
        old: '聆聽 · 選出正確答案',
      ),
      (
        mode: DisplayMode.kids,
        toZh: '看一看，選出意思',
        toTruku: '看一看，找出族語',
        old: '聽一聽，選一選',
      ),
    ]) {
      testWidgets('given ${c.mode.name} 模式 兩個出題方向 when 逐題作答 then 題卡說明各自一句', (
        tester,
      ) async {
        await pumpLesson(
          tester,
          mode: c.mode,
          session: _session(
            questions: [
              _question(
                1,
                direction: 'truku_to_zh',
                prompt: 'huling',
                options: const ['狗', '貓'],
              ),
              _question(2),
            ],
          ),
        );
        expect(find.text(c.toZh), findsOneWidget);
        expect(find.text(c.toTruku), findsNothing);
        expect(find.text(c.old), findsNothing);

        await tapText(tester, '貓');
        await tapText(tester, '下一題 →');

        expect(find.text(c.toTruku), findsOneWidget);
        expect(find.text(c.toZh), findsNothing);
      });
    }
  });

  group('未完成測驗衝突', () {
    Future<List<ApiCall>> pumpLesson(
      WidgetTester tester, {
      required String level,
      required QuizScope scope,
      required List<Map<String, dynamic>> starts,
      DisplayMode mode = DisplayMode.standard,
    }) async {
      usePhoneSurface(tester, size: const Size(414, 1200));
      final calls = installRecordingApi({
        '/api/quiz/start': starts,
        '/api/quiz/abandon': {'ok': true, 'abandoned_level': '初級'},
      });
      await pumpWithDisplayMode(
        tester,
        LessonCardScreen(level: level, scope: scope),
        mode,
      );
      await settle(tester);
      return calls;
    }

    testWidgets('given 只有 conflicting_scope when 開始 then 對話框含舊的與想要的「等級・範圍」，'
        '放棄後以想要的重開', (tester) async {
      final calls = await pumpLesson(
        tester,
        level: '初級',
        scope: QuizScope.sentence,
        starts: [
          _session(sessionId: 'old', conflictingScope: 'sentence'),
          _session(sessionId: 'new', scope: 'sentence'),
        ],
      );

      expect(
        find.text('你還有未完成的「初級・單字」測驗，要繼續完成，還是放棄它改測「初級・句子」？'),
        findsOneWidget,
      );
      expect(find.text('繼續「初級・單字」測驗'), findsOneWidget);

      await tapText(tester, '放棄舊測驗，開始「初級・句子」');
      await tapOne(tester, find.textContaining('放棄並開始'), '放棄並開始');

      expect(bodiesOf(calls, '/api/quiz/abandon'), [
        {'session_id': 'old'},
      ]);
      expect(bodiesOf(calls, '/api/quiz/start'), [
        {'level': '初級', 'scope': 'sentence'},
        {'level': '初級', 'scope': 'sentence'},
      ]);
      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('狗'), findsOneWidget);
    });

    testWidgets('given 只有 conflicting_level when 開始 then 想要的範圍沿用舊值', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        level: '中級',
        scope: QuizScope.word,
        starts: [_session(conflictingLevel: '中級')],
      );

      expect(
        find.text('你還有未完成的「初級・單字」測驗，要繼續完成，還是放棄它改測「中級・單字」？'),
        findsOneWidget,
      );
    });

    testWidgets('given 兒童模式 等級與範圍都衝突 when 開始 then 兒童句型帶「等級・範圍」', (
      tester,
    ) async {
      await pumpLesson(
        tester,
        mode: DisplayMode.kids,
        level: '中級',
        scope: QuizScope.sentence,
        starts: [
          _session(conflictingLevel: '中級', conflictingScope: 'sentence'),
        ],
      );

      expect(find.text('你在「初級・單字」還沒做完，要繼續做，還是改玩「中級・句子」？'), findsOneWidget);
      expect(find.text('繼續玩「初級・單字」'), findsOneWidget);
      expect(find.text('改玩「中級・句子」'), findsOneWidget);
    });

    testWidgets('given 兩個衝突欄位都是 null when 開始 then 不跳對話框', (tester) async {
      await pumpLesson(
        tester,
        level: '初級',
        scope: QuizScope.word,
        starts: [_session()],
      );

      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('狗'), findsOneWidget);
    });
  });

  testWidgets('given 進行中的閱讀紀錄 when 點它 then 用該筆 level、scope 續接、不跳衝突', (
    tester,
  ) async {
    usePhoneSurface(tester, size: const Size(414, 1200));
    final calls = installRecordingApi({
      '/api/history': historyJson([
        historyRecordJson(
          status: 'in_progress',
          level: '中級',
          scope: 'sentence',
          scopeLabel: '句子',
        ),
      ]),
      '/api/quiz/start': _session(level: '中級', scope: 'sentence'),
    });
    await pumpWithDisplayMode(
      tester,
      const HistoryScreen(),
      DisplayMode.standard,
    );
    await settle(tester);

    await tapText(tester, '中級');

    expect(bodiesOf(calls, '/api/quiz/start'), [
      {'level': '中級', 'scope': 'sentence'},
    ]);
    final screen = tester.widget<LessonCardScreen>(
      find.byType(LessonCardScreen),
    );
    expect(screen.scope, QuizScope.sentence);
    expect(find.byType(AppDialog), findsNothing);
  });

  group('分級測驗題卡說明', () {
    Map<String, dynamic> placement({String? answerLang}) => {
      'session_id': 'p1',
      'resumed': false,
      'total_questions': 1,
      'questions': [
        {..._question(1), 'answer_lang': ?answerLang},
      ],
    };

    for (final c in [
      (
        name: '單字分級',
        screen: const QuizPlacementScreen() as Widget,
        path: '/api/quiz/placement/start',
        answerLang: null,
        standard: '選出正確答案',
        kids: '選一選',
      ),
      (
        name: '聽力分級選中文',
        screen: const ListeningPlacementScreen() as Widget,
        path: '/api/listening/placement/start',
        answerLang: 'zh',
        standard: '聆聽 · 選出中文意思',
        kids: '聽一聽，選出意思',
      ),
      (
        name: '聽力分級選族語',
        screen: const ListeningPlacementScreen() as Widget,
        path: '/api/listening/placement/start',
        answerLang: 'truku',
        standard: '聆聽 · 選出聽到的族語',
        kids: '聽一聽，找出你聽到的',
      ),
    ]) {
      for (final mode in [DisplayMode.standard, DisplayMode.kids]) {
        testWidgets('given ${mode.name} 模式 ${c.name} when 作答 then 顯示對應說明', (
          tester,
        ) async {
          usePhoneSurface(tester, size: const Size(414, 1200));
          installRecordingApi({c.path: placement(answerLang: c.answerLang)});
          await pumpWithDisplayMode(tester, c.screen, mode);
          await settle(tester);

          expect(
            find.text(mode == DisplayMode.kids ? c.kids : c.standard),
            findsOneWidget,
          );
        });
      }
    }
  });
}
