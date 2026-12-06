// T-03 驗收測試：閱讀測驗紀錄詳解顯示句子題、單字插圖，中文題也能聽。
// 依 docs/tickets/2026-12-05_測驗範圍改版_任務拆解.md T-03 的驗收條件、介面與預設清單。
// 詳解頁一律從紀錄列表點進去，不綁詳解畫面的建構子。
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/history_models.dart';
import 'package:flutter_application_1/screens/history/history_review_card.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../../helpers/display_mode_test_helpers.dart';
import '../../helpers/flow_test_helpers.dart';
import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

const _imageUrl = 'https://storage.googleapis.com/truku-media/學習詞表/圖片/0789.jpg';
const _promptAudio = 'https://example.com/result.mp3';
const _detailAudio = 'https://example.com/detail.mp3';

Map<String, dynamic> _wordDetail({String? imageUrl}) => {
  'type': 'word',
  'id': 101,
  'truku': 'huling',
  'zh': '狗',
  'en': 'dog',
  'audio_url': _detailAudio,
  'image_url': imageUrl,
  'category': 'nature',
  'level': '初級',
  'explanation': '犬科哺乳動物',
  'context': null,
  'source': null,
};

Map<String, dynamic> _sentenceDetail() => {
  'type': 'sentence',
  'id': 5012,
  'truku': 'Embiyax su hug?',
  'zh': '你好嗎？',
  'en': null,
  'audio_url': _detailAudio,
  'image_url': null,
  'category': null,
  'level': '初級',
  'explanation': null,
  'context': '早安',
  'source': 'conversation',
};

/// 不帶 `word_detail`：新版解析只讀 `detail`。
Map<String, dynamic> _item({
  String itemType = 'word',
  Map<String, dynamic>? detail,
  String? imageUrl,
}) => {
  'question_id': 'q1',
  'order': 1,
  'item_type': itemType,
  'direction': 'zh_to_truku',
  'prompt': itemType == 'word' ? '小狗' : '問候語',
  'audio_url': _promptAudio,
  'image_url': imageUrl,
  'is_correct': true,
  'your_answer': {'option_id': 1, 'text': '我的答案'},
  'correct_answer': {'option_id': 1, 'text': '我的答案'},
  'detail': detail ?? _wordDetail(imageUrl: imageUrl),
};

Map<String, dynamic> _detailResponse(Map<String, dynamic> item) => {
  'session_id': 'session-1',
  'scope': 'word',
  'score': 1,
  'total': 1,
  'completed_at': '2026-09-17T11:16:07.670Z',
  'results': [item],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  Future<void> openDetail(
    WidgetTester tester,
    Map<String, dynamic> item, {
    DisplayMode mode = DisplayMode.standard,
  }) async {
    usePhoneSurface(tester, size: const Size(414, 2200));
    installRecordingApi({
      '/api/history': historyJson([historyRecordJson(level: '初級')]),
      '/api/history/quiz/session-1': _detailResponse(item),
    });
    await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
    await settle(tester);
    await tapText(tester, '初級');
  }

  group('model', () {
    test('given 新格式詳解 when 解析 then 讀到 detail、題型、音檔與插圖', () {
      final item = QuizHistoryDetail.fromJson(
        _detailResponse(_item(imageUrl: _imageUrl)),
      ).results.single;

      expect(item.isSentence, isFalse);
      expect(item.audioUrl, _promptAudio);
      expect(item.imageUrl, _imageUrl);
      expect(item.detail, isA<QuizItemDetail>());
      expect(item.detail.truku, 'huling');
      expect(item.detail.audioUrl, _detailAudio);
      expect(item.detail.imageUrl, _imageUrl);
    });

    test('given 句子題 when 解析 then isSentence 且有場景', () {
      final item = QuizHistoryDetail.fromJson(
        _detailResponse(_item(itemType: 'sentence', detail: _sentenceDetail())),
      ).results.single;

      expect(item.isSentence, isTrue);
      expect(item.detail.context, '早安');
      expect(item.imageUrl, isNull);
    });

    test('given 空的 detail when 解析 then 字串缺值是空字串、id 是 0、其餘 null', () {
      final detail = QuizItemDetail.fromJson(const {});

      expect(detail.type, '');
      expect(detail.truku, '');
      expect(detail.zh, '');
      expect(detail.level, '');
      expect(detail.id, 0);
      expect(detail.en, isNull);
      expect(detail.category, isNull);
      expect(detail.audioUrl, isNull);
      expect(detail.imageUrl, isNull);
      expect(detail.explanation, isNull);
      expect(detail.context, isNull);
      expect(detail.source, isNull);
    });
  });

  for (final mode in DisplayMode.values) {
    testWidgets('given ${mode.name} 模式 單字題 when 看詳解 then 「族語 · 中文」、英文、說明', (
      tester,
    ) async {
      await openDetail(tester, _item(), mode: mode);

      expect(find.text('huling · 狗'), findsOneWidget);
      expect(find.text('dog'), findsOneWidget);
      expect(find.text('犬科哺乳動物'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('given 句子題 when 看詳解 then 標題族語原句、副標中文、說明是場景', (tester) async {
    await openDetail(
      tester,
      _item(itemType: 'sentence', detail: _sentenceDetail()),
    );

    expect(find.byType(ReviewCard), findsOneWidget);
    final card = tester.widget<ReviewCard>(find.byType(ReviewCard));
    expect(card.detailTitle, 'Embiyax su hug?');
    expect(card.detailSubtitle, '你好嗎？');
    expect(card.explanation, '早安');
    expect(find.text('Embiyax su hug?'), findsOneWidget);
    expect(find.text('你好嗎？'), findsOneWidget);
    expect(find.text('早安'), findsOneWidget);
  });

  testWidgets(
    'given zh_to_truku 題 when 看詳解 then 題目列有播放鍵且播 results[].audio_url',
    (tester) async {
      await openDetail(tester, _item());

      expect(find.byType(ReviewCard), findsOneWidget);
      final card = tester.widget<ReviewCard>(find.byType(ReviewCard));
      expect(card.promptText, '小狗');
      expect(card.promptAudioUrl, _promptAudio);
      expect(card.detailAudioUrl, _detailAudio);
      expect(find.byIcon(Icons.volume_up), findsOneWidget);
    },
  );

  testWidgets('given 單字題有 image_url when 看詳解 then 插圖在詳解區上方、高度不超過 120', (
    tester,
  ) async {
    await withImageResponse(tester, 200, () async {
      await openDetail(tester, _item(imageUrl: _imageUrl));
      await loadImages(tester);

      expect(networkImage(_imageUrl), findsOneWidget);
      final rect = tester.getRect(networkImage(_imageUrl));
      expect(rect.height, greaterThan(0));
      expect(rect.height, lessThanOrEqualTo(120));
      expect(
        rect.bottom,
        lessThanOrEqualTo(tester.getRect(find.text('huling · 狗')).top),
      );
      expect(rect.top, greaterThan(tester.getRect(find.text('你的作答')).bottom));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('given 插圖載入失敗 when 看詳解 then 不顯示、不報錯', (tester) async {
    await withImageResponse(tester, 404, () async {
      await openDetail(tester, _item(imageUrl: _imageUrl));
      await loadImages(tester);

      expect(tester.takeException(), isNull);
      expect(networkImage(_imageUrl), findsOneWidget, reason: '應該有嘗試載入插圖');
      expect(tester.getSize(networkImage(_imageUrl)).height, 0);
      expect(find.text('huling · 狗'), findsOneWidget);
    });
  });

  testWidgets(
    'given 改版前舊紀錄（detail.type: word、沒有 image_url）when 看詳解 then 照常顯示',
    (tester) async {
      final old = _item()
        ..remove('item_type')
        ..remove('image_url');
      (old['detail'] as Map<String, dynamic>).remove('image_url');

      await openDetail(tester, old);

      expect(find.text('huling · 狗'), findsOneWidget);
      expect(find.text('dog'), findsOneWidget);
      expect(anyNetworkImage, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  group('ReviewCard.imageUrl', () {
    Future<void> pumpCard(WidgetTester tester, {String? imageUrl}) =>
        tester.pumpWidget(
          wrap(
            SingleChildScrollView(
              child: ReviewCard(
                order: 1,
                promptText: '小狗',
                promptAudioUrl: null,
                isCorrect: true,
                yourAnswerText: 'huling',
                correctAnswerText: 'huling',
                detailTitle: 'huling · 狗',
                detailSubtitle: 'dog',
                explanation: null,
                detailAudioUrl: null,
                imageUrl: imageUrl,
                // 不 dispose：測試環境的 audioplayers channel 是假的。
                player: AudioPlayer(),
                sessionId: 's',
                questionId: 'q',
                questionType: 'quiz',
              ),
            ),
          ),
        );

    testWidgets('given 沒給 imageUrl when 顯示 then 沒有插圖', (tester) async {
      await pumpCard(tester);

      expect(anyNetworkImage, findsNothing);
    });

    testWidgets('given 給了 imageUrl when 顯示 then 有插圖、高度不超過 120', (tester) async {
      await withImageResponse(tester, 200, () async {
        await pumpCard(tester, imageUrl: _imageUrl);
        await loadImages(tester);

        expect(networkImage(_imageUrl), findsOneWidget);
        expect(
          tester.getSize(networkImage(_imageUrl)).height,
          lessThanOrEqualTo(120),
        );
      });
    });
  });
}
