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
import 'package:flutter_application_1/screens/survey/survey_screen.dart';
import 'package:flutter_application_1/services/survey_service.dart';
import 'package:flutter_application_1/services/user_service.dart';

import '../helpers/widget_test_helpers.dart';

const _url = 'https://script.google.com/macros/s/abc/exec';
const _echoUrl = 'https://script.googleusercontent.com/macros/echo?k=1';
const _uid = 'firebase-uid-abc';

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
  });
}
