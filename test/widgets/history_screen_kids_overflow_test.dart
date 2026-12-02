// 兒童模式紀錄列的右欄分數「做到第 a 題／共 b 題」較長，360dp 寬時左欄徽章不能溢出。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_application_1/core/network/api_client.dart';
import 'package:flutter_application_1/screens/history/history_screen.dart';
import 'package:flutter_application_1/services/display_mode_controller.dart';

import '../helpers/display_mode_test_helpers.dart';
import '../helpers/flow_test_helpers.dart';
import '../helpers/widget_test_helpers.dart';

Map<String, dynamic> _record({
  required String type,
  String? mode,
  String? modeLabel,
  required int answered,
  required int total,
}) => {
  'type': type,
  'type_label': type == 'quiz' ? '單字學習' : '聽力測驗',
  'session_id': 'session-1',
  'status': 'in_progress',
  'status_label': '進行中',
  'level': '初級',
  'mode': ?mode,
  'mode_label': ?modeLabel,
  'score': null,
  'answered_count': answered,
  'total_questions': total,
  'started_at': '2026-09-17T11:15:59.658Z',
  'last_active_at': '2026-09-17T11:16:07.243Z',
  'completed_at': null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stubCommonChannels(audio: true);
    resetGlobals();
  });
  tearDown(restoreHttp);

  Future<void> pumpRow(
    WidgetTester tester,
    DisplayMode mode,
    Map<String, dynamic> record,
  ) async {
    usePhoneSurface(tester, size: const Size(360, 640));
    ApiClient.httpClient = MockClient(
      (_) async => jsonResponse({
        'records': [record],
        'page_info': {'next_cursor': null, 'has_more': false},
      }),
    );
    await pumpWithDisplayMode(tester, const HistoryScreen(), mode);
    await pumpFrames(tester, times: 10);
  }

  final longBadges = _record(
    type: 'listening',
    mode: 'sentence_to_zh',
    modeLabel: '聽句子選中文',
    answered: 3,
    total: 10,
  );
  final oneBadge = _record(type: 'listening', answered: 12, total: 20);

  for (final entry in {
    '兩顆徽章、作答 3/10': longBadges,
    '一顆徽章、作答 12/20': oneBadge,
  }.entries) {
    for (final mode in DisplayMode.values) {
      testWidgets(
        'given ${mode.name} 模式 ${entry.key} when 360dp 寬顯示 then 不溢出',
        (tester) async {
          await pumpRow(tester, mode, entry.value);

          expect(find.text('初級'), findsOneWidget, reason: '確認列已渲染');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
