// 使用者回饋問卷驗收（docs/tickets/2026-12-16_使用者回饋問卷_任務拆解.md T-01、T-02）。
//
// 只依任務卡的驗收條件與「介面」段寫，不依實作推期望值。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/models/user_model.dart';
import 'package:flutter_application_1/screens/profile/profile_screen.dart';
import 'package:flutter_application_1/screens/survey/survey_questions.dart';
import 'package:flutter_application_1/screens/survey/survey_screen.dart';
import 'package:flutter_application_1/services/survey_service.dart';
import 'package:flutter_application_1/services/user_service.dart';
import 'package:flutter_application_1/shared/widgets/app_back_button.dart';

import '../helpers/widget_test_helpers.dart';

const _url = 'https://script.google.com/macros/s/abc/exec';
const _echoUrl = 'https://script.googleusercontent.com/macros/echo?k=1';
const _uid = 'firebase-uid-abc';

const _likertIds = [
  'sus_1', 'sus_2', 'sus_3', 'sus_4', 'sus_5', //
  'sus_6', 'sus_7', 'sus_8', 'sus_9', 'sus_10',
  'pu_1', 'pu_2', 'pu_3', 'pu_4', 'sat_1', 'rec_1',
];

Map<String, dynamic> _fixture() {
  final json = jsonDecode(
    File('test/fixtures/api_spec/survey_payload.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return json..removeWhere((k, _) => k.startsWith('_'));
}

Map<String, int> _answers() =>
    (_fixture()['answers'] as Map<String, dynamic>).cast<String, int>();
Map<String, String> _background() =>
    (_fixture()['background'] as Map<String, dynamic>).cast<String, String>();

/// 假的 Apps Script：POST 回 302，結果要再 GET `Location` 才拿得到。
class _FakeScript {
  final posts = <http.Request>[];
  Map<String, Object?> reply = {'ok': true};

  /// 非 null 時取代 POST 的正常行為（離線、500、卡住）。
  Future<http.Response> Function()? failPost;

  late final client = MockClient((request) async {
    if (request.method == 'POST') {
      posts.add(request);
      if (failPost != null) return failPost!();
      return http.Response('', 302, headers: {'location': _echoUrl});
    }
    expect(request.url.toString(), _echoUrl);
    return jsonResponse(reply);
  });

  Map<String, dynamic> body(int i) =>
      jsonDecode(posts[i].body) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final originalLoader = SurveyService.endpointLoader;
  final originalClient = SurveyService.httpClient;
  final originalUserId = SurveyService.userIdProvider;
  late _FakeScript script;

  setUp(() {
    stubCommonChannels();
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Truku',
      packageName: 'test',
      version: '1.1.3',
      buildNumber: '26',
      buildSignature: '',
    );
    script = _FakeScript();
    SurveyService.endpointLoader = () async => _url;
    SurveyService.httpClient = script.client;
    SurveyService.userIdProvider = () => _uid;
  });
  tearDown(() {
    SurveyService.endpointLoader = originalLoader;
    SurveyService.httpClient = originalClient;
    SurveyService.userIdProvider = originalUserId;
    restoreHttp();
    UserService.clearCache();
  });

  Future<SurveySubmitResult> submit() => SurveyService.submit(
    answers: _answers(),
    background: _background(),
    comment: '希望多一點聽力題',
  );

  group('T-01 題目定義', () {
    test('given 題目定義 when 讀取 then id、順序、選項代碼與研究說明照任務卡', () {
      expect([
        for (final s in surveyLikertSections)
          for (final i in s.items) i.id,
      ], _likertIds);
      expect(
        {
          for (final q in surveyBackground)
            q.id: [for (final o in q.options) o.code],
        },
        {
          'bg_age': [
            'under_18',
            '18_24',
            '25_34',
            '35_44',
            '45_54',
            '55_up',
            'decline',
          ],
          'bg_truku': ['yes', 'no', 'decline'],
          'bg_language': ['none', 'words', 'basic', 'fluent', 'decline'],
        },
      );
      expect(
        surveyIntro,
        '本問卷去識別化，結果將用於改善 App 與學術研究（論文發表）。約需 3 分鐘，可自由決定是否填寫；送出即表示同意上述用途。',
      );
      expect(surveyBackground.first.options.first.label, '未滿 18 歲');
    });
  });

  group('T-01 服務', () {
    test('given 各種 survey_url when 讀端點 then 只接受 https', () async {
      for (final (raw, expected) in [
        ('', null),
        ('http://script.google.com/x', null),
        (_url, _url),
      ]) {
        SurveyService.endpointLoader = () async => raw;
        expect(await SurveyService.endpoint(), expected, reason: '"$raw"');
      }
    });

    test('given uid 與作答 when 組 payload then 與共用樣本完全一致（不含 uid、email）', () {
      expect(SurveyService.respondentHash(_uid), _fixture()['respondent_hash']);

      final payload = SurveyService.buildPayload(
        userId: _uid,
        appVersion: '1.1.3+26',
        platform: 'android',
        // 傳本地時間，payload 要是 UTC。
        submittedAt: DateTime.utc(2026, 12, 16, 8, 30).toLocal(),
        answers: _answers(),
        background: _background(),
        comment: '希望多一點聽力題',
      );

      expect(jsonDecode(jsonEncode(payload)), _fixture());
    });

    test('given 後端 302 when 送出 then 以 text/plain POST、跟隨後成功並記已填', () async {
      expect(await SurveyService.hasSubmitted(), isFalse);

      expect(await submit(), SurveySubmitResult.success);

      final post = script.posts.single;
      expect(post.url.toString(), _url);
      expect(post.headers['content-type'], startsWith('text/plain'));
      final body = script.body(0);
      expect(body.keys.toSet(), _fixture().keys.toSet());
      expect(body['respondent_hash'], _fixture()['respondent_hash']);
      expect(body['app_version'], '1.1.3+26');
      expect(body['platform'], isIn(['android', 'ios']));
      expect(body['submitted_at'], endsWith('Z'));
      expect(body['answers'], _answers());
      expect(body['background'], _background());
      expect(post.body, isNot(contains(_uid)));
      expect(await SurveyService.hasSubmitted(), isTrue);

      SurveyService.userIdProvider = () => 'another-account';
      expect(await SurveyService.hasSubmitted(), isFalse, reason: '同裝置別的帳號');
    });

    test('given 後端回重複 when 送出 then 回 duplicate 並記已填', () async {
      script.reply = {'ok': false, 'error': 'duplicate'};

      expect(await submit(), SurveySubmitResult.duplicate);
      expect(await SurveyService.hasSubmitted(), isTrue);
    });

    test('given 離線、伺服器錯誤、格式錯誤 when 送出 then 丟 SurveyException 且不記已填', () async {
      final failures = <String, Future<http.Response> Function()>{
        '離線': () async => throw http.ClientException('offline'),
        '500': () async => http.Response('oops', 500),
        'invalid': () async => jsonResponse({'ok': false, 'error': 'invalid'}),
        '非 JSON': () async => http.Response('<html></html>', 200),
      };
      for (final MapEntry(:key, :value) in failures.entries) {
        script.failPost = value;
        await expectLater(
          submit(),
          throwsA(isA<SurveyException>()),
          reason: key,
        );
        expect(await SurveyService.hasSubmitted(), isFalse, reason: key);
      }
    });
  });

  group('T-01 問卷頁', () {
    Finder key(String value) => find.byKey(ValueKey(value));

    Future<void> tapKey(WidgetTester tester, String value) async {
      await tester.ensureVisible(key(value));
      await tester.pumpAndSettle();
      await tester.tap(key(value));
      await tester.pump();
    }

    /// 從首頁 push 進問卷，返回鍵才有地方回。畫面拉很高，讓整頁一次建出來。
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 36000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SurveyScreen()),
              ),
              child: const Text('開問卷'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('開問卷'));
      await tester.pumpAndSettle();
    }

    Future<void> fillAll(WidgetTester tester) async {
      for (final e in _answers().entries) {
        await tapKey(tester, 'survey_${e.key}_${e.value}');
      }
      for (final e in _background().entries) {
        await tapKey(tester, 'survey_${e.key}_${e.value}');
      }
    }

    testWidgets('given 未填過 when 開問卷 then 依序顯示說明、各題、背景、文字欄與返回鍵', (tester) async {
      await open(tester);

      expect(find.text(surveyIntro), findsOneWidget);
      expect(find.byType(AppBackButton), findsOneWidget);
      expect(find.textContaining('非常不同意'), findsWidgets);
      expect(find.textContaining('非常同意'), findsWidgets);
      for (final id in _likertIds) {
        for (var score = 1; score <= 5; score++) {
          expect(key('survey_${id}_$score'), findsOneWidget);
        }
      }
      var previous = tester.getTopLeft(find.text(surveyIntro)).dy;
      for (final value in [
        for (final id in _likertIds) 'survey_${id}_1',
        'survey_bg_age_under_18',
        'survey_bg_truku_yes',
        'survey_bg_language_none',
        'survey_comment',
      ]) {
        final dy = tester.getTopLeft(key(value)).dy;
        expect(dy, greaterThan(previous), reason: '$value 的順序');
        previous = dy;
      }
    });

    testWidgets('given 還沒填完 when 按送出 then 不送，並顯示還差幾題；填完（文字留空）才送', (
      tester,
    ) async {
      final remaining = RegExp(r'(差|剩|還有)\D*(\d+)\s*題');
      await open(tester);
      expect(find.textContaining(RegExp(r'(差|剩|還有)\D*19\s*題')), findsWidgets);

      final entries = [..._answers().entries, ..._background().entries];
      for (final e in entries.take(entries.length - 1)) {
        await tapKey(tester, 'survey_${e.key}_${e.value}');
      }
      expect(find.textContaining(RegExp(r'(差|剩|還有)\D*1\s*題')), findsWidgets);
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();
      expect(script.posts, isEmpty);

      await tapKey(tester, 'survey_${entries.last.key}_${entries.last.value}');
      expect(find.textContaining(remaining), findsNothing);
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();

      expect(script.body(0)['answers'], _answers());
      expect(script.body(0)['background'], _background());
      expect(script.body(0)['comment'], '');
    });

    testWidgets('given 送出成功 when 再次進入 then 先見感謝畫面、之後顯示已填過', (tester) async {
      await open(tester);
      await fillAll(tester);
      await tester.enterText(key('survey_comment'), '很好用');
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();

      expect(find.textContaining('謝謝'), findsWidgets);
      expect(script.body(0)['comment'], '很好用');

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      expect(find.text('開問卷'), findsOneWidget, reason: '送出後返回不必確認');
      await tester.tap(find.text('開問卷'));
      await tester.pumpAndSettle();

      expect(find.textContaining('你已經填過了'), findsOneWidget);
      expect(key('survey_submit'), findsNothing);
      expect(key('survey_sus_1_1'), findsNothing);
    });

    testWidgets('given 後端回重複 when 送出 then 顯示你已經填過了', (tester) async {
      script.reply = {'ok': false, 'error': 'duplicate'};
      await open(tester);
      await fillAll(tester);
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();

      expect(find.textContaining('你已經填過了'), findsOneWidget);
      expect(key('survey_submit'), findsNothing);
      expect(await SurveyService.hasSubmitted(), isTrue);
    });

    testWidgets('given 送出中 when 連按 then 只送一次；失敗後答案保留可再送', (tester) async {
      final gate = Completer<http.Response>();
      script.failPost = () => gate.future;
      await open(tester);
      await fillAll(tester);
      await tester.enterText(key('survey_comment'), '很好用');

      await tapKey(tester, 'survey_submit');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(key('survey_submit'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(script.posts, hasLength(1));

      gate.complete(http.Response('oops', 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('謝謝'), findsNothing);
      expect(find.textContaining(RegExp('失敗|無法|錯誤')), findsWidgets);

      script.failPost = null;
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();

      expect(script.posts, hasLength(2));
      expect(script.body(1)['answers'], _answers());
      expect(script.body(1)['background'], _background());
      expect(script.body(1)['comment'], '很好用');
      expect(find.textContaining('謝謝'), findsWidgets);
    });

    testWidgets('given 伺服器沒回應 when 逾時 then 顯示錯誤且可再送', (tester) async {
      script.failPost = () => Completer<http.Response>().future;
      await open(tester);
      await fillAll(tester);
      await tapKey(tester, 'survey_submit');
      await tester.pump(const Duration(minutes: 3));
      await tester.pumpAndSettle();

      expect(find.textContaining(RegExp('失敗|無法|錯誤|逾時')), findsWidgets);
      script.failPost = null;
      await tapKey(tester, 'survey_submit');
      await tester.pumpAndSettle();
      expect(script.posts, hasLength(2));
      expect(find.textContaining('謝謝'), findsWidgets);
    });

    testWidgets('given 有填答 when 返回 then 先確認：繼續填寫留下、離開才退出', (tester) async {
      await open(tester);
      await tapKey(tester, 'survey_sus_1_3');

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      expect(find.text('離開'), findsOneWidget);
      await tester.tap(find.text('繼續填寫'));
      await tester.pumpAndSettle();
      expect(find.byType(SurveyScreen), findsOneWidget);

      // 系統返回鍵也要確認。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('離開'));
      await tester.pumpAndSettle();
      expect(find.byType(SurveyScreen), findsNothing);
    });

    testWidgets('given 什麼都沒填 when 返回 then 直接退出', (tester) async {
      await open(tester);

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();

      expect(find.byType(SurveyScreen), findsNothing);
    });
  });

  group('T-01 設定頁入口', () {
    Future<void> openProfile(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 15000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('given 有 survey_url when 開我的分頁 then App 設定下方有入口、點了開問卷', (
      tester,
    ) async {
      await openProfile(tester);

      final entry = find.text('使用者回饋問卷');
      expect(
        tester.getTopLeft(entry).dy,
        greaterThan(tester.getTopLeft(find.text('顯示模式')).dy),
      );
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(SurveyScreen), findsOneWidget);
    });

    testWidgets('given 沒有 survey_url when 開我的分頁 then 沒有入口', (tester) async {
      SurveyService.endpointLoader = () async => '';
      await openProfile(tester);

      expect(find.text('顯示模式'), findsOneWidget);
      expect(find.text('使用者回饋問卷'), findsNothing);
    });
  });

  group('T-02 邀請條件', () {
    final day1 = DateTime(2026, 12, 1, 12);
    DateTime day(int n) => day1.add(Duration(days: n - 1));
    final adult = DateTime(1990, 1, 1);

    UserModel user({DateTime? createdAt, DateTime? birthDate}) => UserModel(
      uid: 7,
      email: 'a@b.c',
      createdAt: createdAt ?? DateTime(2026, 1, 1),
      birthDate: birthDate,
    );

    Future<bool> claim(int n, {UserModel? as, bool kidsMode = false}) =>
        SurveyService.claimInvite(
          user: as ?? user(birthDate: adult),
          kidsMode: kidsMode,
          now: day(n),
        );

    test('given 舊帳號 when 第 3 個不同日期進首頁 then 邀請一次', () async {
      expect(await claim(1), isFalse);
      expect(await claim(1), isFalse, reason: '同一天不重複計');
      expect(await claim(1), isFalse);
      expect(await claim(2), isFalse);
      expect(await claim(4), isTrue, reason: '累計 3 天，不必連續');
      expect(await claim(4), isFalse, reason: '已邀請');
      expect(await claim(5), isFalse, reason: '已邀請');
    });

    test('given 已累計 3 天 when 帳號未滿 7 天 then 不邀請，滿 7 天才邀請', () async {
      // 建立於 day(1)：day(7) 是第 6 天，day(8) 滿 7 天。
      final young = user(createdAt: day(1), birthDate: adult);
      expect(await claim(2, as: young), isFalse);
      expect(await claim(3, as: young), isFalse);
      expect(await claim(7, as: young), isFalse);
      expect(await claim(8, as: young), isTrue);
    });

    test('given 未成年、沒生日或兒童模式 when 天數已滿 then 不邀請，之後符合仍可邀請', () async {
      final minor = user(birthDate: DateTime(2016, 1, 1));
      final noBirthDate = user();
      expect(await claim(1, as: minor), isFalse);
      expect(await claim(2, as: minor), isFalse);
      expect(await claim(3, as: minor), isFalse);
      expect(await claim(4, as: noBirthDate), isFalse);
      expect(await claim(5, kidsMode: true), isFalse);

      expect(await claim(6), isTrue);
    });

    test('given 條件都滿足 when canShow 回 false then 不邀請也不記已邀請，下次仍可', () async {
      await claim(1);
      await claim(2);
      Future<bool> claimShowing(int n, bool showing) =>
          SurveyService.claimInvite(
            user: user(birthDate: adult),
            kidsMode: false,
            now: day(n),
            canShow: () => showing,
          );

      expect(await claimShowing(3, false), isFalse);
      expect(await claimShowing(3, true), isTrue);
      expect(await claimShowing(4, true), isFalse, reason: '已邀請');
    });

    test('given 已填過 when 條件都滿足 then 不邀請', () async {
      await submit();
      for (var n = 1; n <= 4; n++) {
        expect(await claim(n), isFalse, reason: 'day $n');
      }
    });

    test('given 沒有 survey_url when 條件都滿足 then 不邀請', () async {
      SurveyService.endpointLoader = () async => '';
      for (var n = 1; n <= 4; n++) {
        expect(await claim(n), isFalse, reason: 'day $n');
      }
    });
  });
}
