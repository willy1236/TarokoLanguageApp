// T-04 驗收測試：聽力訂正與聽力紀錄詳解顯示單字插圖與句子族語。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-04 的驗收條件、介面與預設清單。
// 紀錄詳解一律從紀錄列表點進去，不綁詳解畫面的建構子。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/history_models.dart';
import 'package:flutter_application_1/models/listening_models.dart';
import 'package:flutter_application_1/models/placement_models.dart';
import 'package:flutter_application_1/screens/history/history_review_card.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/screens/learn/listening_correction_screen.dart';
import 'package:flutter_application_1/screens/learn/placement_result_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

const _imageUrl = 'https://storage.googleapis.com/truku-media/學習詞表/圖片/0321.jpg';

Map<String, dynamic> _wordItem({String? imageUrl}) => {
  'question_id': 'lq1',
  'order': 1,
  'item_type': 'word',
  'answer_lang': 'zh',
  'prompt_audio_url': 'https://example.com/prompt.mp3',
  'image_url': imageUrl,
  'is_correct': false,
  'your_answer': {'option_id': 2, 'text': '貓'},
  'correct_answer': {'option_id': 1, 'text': '小狗'},
  'detail': {
    'type': 'word',
    'id': 101,
    'truku': 'huling',
    'zh': '狗',
    'en': 'dog',
    'category': 'nature',
    'level': '初級',
    'audio_url': 'https://example.com/word.mp3',
    'explanation': '犬科哺乳動物',
    'context': null,
    'source': null,
    'image_url': imageUrl,
  },
};

/// 選中文的句子題：族語原句不在選項裡，只能靠詳解看到。
Map<String, dynamic> _sentenceItem() => {
  'question_id': 'lq2',
  'order': 2,
  'item_type': 'sentence',
  'answer_lang': 'zh',
  'prompt_audio_url': 'https://example.com/s.mp3',
  'image_url': null,
  'is_correct': true,
  'your_answer': {'option_id': 5012, 'text': '你最近好嗎'},
  'correct_answer': {'option_id': 5012, 'text': '你最近好嗎'},
  'detail': {
    'type': 'sentence',
    'id': 5012,
    'truku': 'Embiyax su hug?',
    'zh': '你好嗎？',
    'en': null,
    'category': null,
    'level': '初級',
    'audio_url': 'https://example.com/s.mp3',
    'explanation': null,
    'context': '早安',
    'source': 'conversation',
    'image_url': null,
  },
};

/// 改版前的回應：沒有 item_type、answer_lang、image_url。
Map<String, dynamic> _oldItem() {
  final item = _wordItem()
    ..remove('item_type')
    ..remove('answer_lang')
    ..remove('image_url');
  (item['detail'] as Map<String, dynamic>).remove('image_url');
  return item;
}

Map<String, dynamic> _response(
  List<Map<String, dynamic>> results, {
  String? mode,
}) => {
  'session_id': 'session-1',
  'mode': mode,
  'scope': 'mixed',
  'score': 1,
  'total': results.length,
  'completed_at': '2026-09-17T11:16:07.670Z',
  'results': results,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  Future<void> openCorrection(
    WidgetTester tester,
    Map<String, dynamic> response, {
    DisplayMode mode = DisplayMode.standard,
  }) async {
    usePhoneSurface(tester, size: const Size(414, 2400));
    await pumpWithDisplayMode(
      tester,
      ListeningCorrectionScreen(
        result: ListeningResult.fromJson(response),
        level: '初級',
      ),
      mode,
    );
    await settle(tester, times: 3);
  }

  Future<void> openHistoryDetail(
    WidgetTester tester,
    Map<String, dynamic> response, {
    DisplayMode mode = DisplayMode.standard,
  }) async {
    usePhoneSurface(tester, size: const Size(414, 2400));
    installRecordingApi({
      '/api/history': historyJson([
        historyRecordJson(
          type: 'listening',
          level: '初級',
          scope: 'mixed',
          scopeLabel: '單字＋句子',
        ),
      ]),
      '/api/history/listening/session-1': response,
    });
    await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
    await settle(tester);
    await tapText(tester, '初級');
  }

  group('model', () {
    test('given mode: null 的交卷回應 when 解析 then 有題型、插圖與共用詳解', () {
      final result = ListeningResult.fromJson(
        _response([_wordItem(imageUrl: _imageUrl), _sentenceItem()]),
      );

      expect(result.mode, isNull);
      expect(result.results[0].isSentence, isFalse);
      expect(result.results[0].imageUrl, _imageUrl);
      expect(result.results[0].detail, isA<QuizItemDetail>());
      expect(result.results[0].detail.imageUrl, _imageUrl);
      expect(result.results[1].isSentence, isTrue);
      expect(result.results[1].imageUrl, isNull);
    });

    test('given mode: null 的紀錄詳解 when 解析 then 有題型與插圖', () {
      final detail = ListeningHistoryDetail.fromJson(
        _response([_wordItem(imageUrl: _imageUrl), _sentenceItem()]),
      );

      expect(detail.mode, isNull);
      expect(detail.results[0].isSentence, isFalse);
      expect(detail.results[0].imageUrl, _imageUrl);
      expect(detail.results[1].isSentence, isTrue);
    });
  });

  for (final screen in [
    (name: '聽力訂正頁', open: openCorrection),
    (name: '聽力紀錄詳解', open: openHistoryDetail),
  ]) {
    group(screen.name, () {
      testWidgets('given 單字題有 image_url when 顯示 then 插圖在詳解區上方、高度不超過 120', (
        tester,
      ) async {
        await withImageResponse(tester, 200, () async {
          await screen.open(
            tester,
            _response([_wordItem(imageUrl: _imageUrl)]),
          );
          await loadImages(tester);

          expect(networkImage(_imageUrl), findsOneWidget);
          final rect = tester.getRect(networkImage(_imageUrl));
          expect(rect.height, greaterThan(0));
          expect(rect.height, lessThanOrEqualTo(120));
          expect(
            rect.bottom,
            lessThanOrEqualTo(tester.getRect(find.text('huling · 狗')).top),
          );
          expect(tester.takeException(), isNull);
        });
      });

      for (final mode in DisplayMode.values) {
        testWidgets('given ${mode.name} 模式 單字與句子題 when 顯示 then 詳解依題型分兩種格式', (
          tester,
        ) async {
          await screen.open(
            tester,
            _response([_wordItem(), _sentenceItem()]),
            mode: mode,
          );

          final cards = tester
              .widgetList<ReviewCard>(find.byType(ReviewCard))
              .toList();
          expect(cards, hasLength(2));
          expect(cards[0].detailTitle, 'huling · 狗');
          expect(cards[0].detailSubtitle ?? '', '');
          expect(cards[0].explanation, '犬科哺乳動物');
          expect(cards[1].detailTitle, 'Embiyax su hug?');
          expect(cards[1].detailSubtitle, '你好嗎？');
          expect(cards[1].explanation, '早安');
          expect(find.text('Embiyax su hug?'), findsOneWidget);
          expect(anyNetworkImage, findsNothing);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('given 改版前舊紀錄 when 顯示 then 照常顯示', (tester) async {
        await screen.open(tester, _response([_oldItem()], mode: 'word_to_zh'));

        expect(find.text('huling · 狗'), findsOneWidget);
        expect(find.text('犬科哺乳動物'), findsOneWidget);
        expect(anyNetworkImage, findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }

  group('聽力分級結果頁顯示不變', () {
    Map<String, dynamic> placement(Map<String, dynamic> detail) => {
      'session_id': 'p1',
      'score': 0,
      'total': 1,
      'result_level': '中級',
      'completed_at': '2026-09-17T00:00:00Z',
      'results': [
        {
          'question_id': 'q1',
          'order': 1,
          'item_type': 'word',
          'answer_lang': 'zh',
          'prompt_audio_url': 'https://example.com/b.mp3',
          'is_correct': false,
          'your_answer': {'option_id': 2, 'text': '貓'},
          'correct_answer': {'option_id': 1, 'text': '小狗'},
          'detail': {...detail, 'image_url': null},
        },
      ],
    };

    Future<void> pumpResult(
      WidgetTester tester,
      Map<String, dynamic> detail,
    ) async {
      usePhoneSurface(tester, size: const Size(414, 2200));
      await pumpWithDisplayMode(
        tester,
        PlacementResultScreen(
          result: PlacementResult.fromJson(placement(detail)),
          title: '聽力分級測驗',
        ),
        DisplayMode.standard,
      );
      await settle(tester, times: 3);
    }

    testWidgets('given 詳解有族語 when 顯示 then 題目列是族語', (tester) async {
      await pumpResult(tester, {'type': 'word', 'id': 1, 'truku': 'huling'});

      expect(find.text('huling'), findsOneWidget);
      expect(find.text('小狗'), findsOneWidget);
      expect(anyNetworkImage, findsNothing);
    });

    testWidgets('given 詳解缺族語 when 顯示 then 沒有空的題目列、不報錯', (tester) async {
      await pumpResult(tester, {'type': 'word', 'id': 1, 'zh': '狗'});

      expect(find.text(''), findsNothing);
      expect(find.text('小狗'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
