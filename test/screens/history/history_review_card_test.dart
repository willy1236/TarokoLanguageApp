// ReviewCard 的發音按鈕：題目列與詳解列網址相同時只留一顆，不同時兩顆，
// 都沒有音檔時一顆都不畫。

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/screens/history/history_review_card.dart';

import 'package:flutter_application_1/shared/widgets/app_back_button.dart';

import '../../helpers/quiz_scope_test_helpers.dart';
import '../../helpers/widget_test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => stubCommonChannels(audio: true));

  Future<void> pumpCard(
    WidgetTester tester, {
    String? promptAudioUrl,
    String? detailAudioUrl,
    String? imageUrl,
  }) async {
    // 不 dispose：測試環境的 audioplayers channel 是假的，dispose 會等不到回應而卡住。
    final player = AudioPlayer();
    await tester.pumpWidget(
      wrap(
        SingleChildScrollView(
          child: ReviewCard(
            order: 1,
            promptText: 'embiyax su hug?',
            promptAudioUrl: promptAudioUrl,
            isCorrect: true,
            yourAnswerText: '你好嗎？',
            correctAnswerText: '你好嗎？',
            detailTitle: 'embiyax su hug?',
            detailSubtitle: '你好嗎？',
            explanation: null,
            detailAudioUrl: detailAudioUrl,
            imageUrl: imageUrl,
            player: player,
            sessionId: 's',
            questionId: 'q',
            questionType: 'quiz',
          ),
        ),
      ),
    );
  }

  final playIcons = find.byWidgetPredicate(
    (w) =>
        w is Icon && (w.icon == Icons.volume_up || w.icon == Icons.play_arrow),
  );

  testWidgets('兩個網址相同時只有題目旁一顆，標籤為「發音」', (tester) async {
    await pumpCard(
      tester,
      promptAudioUrl: 'https://example.com/a.mp3',
      detailAudioUrl: 'https://example.com/a.mp3',
    );

    expect(playIcons, findsOneWidget);
    expect(find.byIcon(Icons.volume_up), findsOneWidget);
    expect(find.text('發音'), findsOneWidget);
    expect(find.text('原題發音'), findsNothing);
    expect(find.text('標準發音'), findsNothing);
  });

  testWidgets('兩個網址不同時兩顆，標籤維持原題／標準發音', (tester) async {
    await pumpCard(
      tester,
      promptAudioUrl: 'https://example.com/sentence.mp3',
      detailAudioUrl: 'https://example.com/word.mp3',
    );

    expect(playIcons, findsNWidgets(2));
    expect(find.text('原題發音'), findsOneWidget);
    expect(find.text('標準發音'), findsOneWidget);
  });

  testWidgets('有插圖時兩顆不同網址的播放鍵仍在', (tester) async {
    await withImageResponse(tester, 200, () async {
      await pumpCard(
        tester,
        promptAudioUrl: 'https://example.com/sentence.mp3',
        detailAudioUrl: 'https://example.com/word.mp3',
        imageUrl: 'https://example.com/word.jpg',
      );
      await loadImages(tester);

      expect(networkImage('https://example.com/word.jpg'), findsOneWidget);
      expect(playIcons, findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('都沒有音檔時不畫發音按鈕', (tester) async {
    await pumpCard(tester);

    expect(playIcons, findsNothing);
    expect(find.text('發音'), findsNothing);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('無題幹時發音按鈕與作答同列且在右側，長文字換行不溢出（字級 $scale）', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = AudioPlayer();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 800),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: ReviewCard(
                  order: 1,
                  promptText: null,
                  promptAudioUrl: 'https://example.com/a.mp3',
                  isCorrect: false,
                  yourAnswerText: '很長很長很長很長很長很長很長很長很長很長很長很長的作答文字',
                  correctAnswerText: '很長很長很長很長很長很長很長很長很長很長很長很長的正確答案',
                  detailTitle: 't',
                  detailSubtitle: null,
                  explanation: null,
                  detailAudioUrl: 'https://example.com/a.mp3',
                  player: player,
                  sessionId: 's',
                  questionId: 'q',
                  questionType: 'quiz',
                ),
              ),
            ),
          ),
        ),
      );

      final button = tester.getRect(find.byIcon(Icons.volume_up));
      final label = tester.getRect(find.text('你的作答'));
      expect(button.left, greaterThan(label.right));
      expect(button.top, lessThan(tester.getRect(find.text('正確答案')).bottom));
      expect(button.bottom, greaterThan(label.top));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [360.0, 800.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('ScoreHeader 返回鍵不壓到標題（寬 $width、字級 $scale）', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: TextScaler.linear(scale),
              ),
              child: const Scaffold(
                body: ScoreHeader(
                  leading: AppBackButton(onDark: true),
                  title: '初級 · 單字學習測驗 · 第 1 單元',
                  score: 3,
                  total: 5,
                ),
              ),
            ),
          ),
        );

        final back = tester.getRect(find.byType(AppBackButton));
        final title = tester.getRect(find.textContaining('初級'));
        expect(back.bottom, lessThanOrEqualTo(title.top));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
