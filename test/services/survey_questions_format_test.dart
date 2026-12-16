// 收件端只收符合格式的 id 與選項代碼；不符的題目會讓所有人都送不出去。
// 格式直接讀 Code.gs，兩邊不會各改各的。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/screens/survey/survey_questions.dart';

void main() {
  final script = File('tool/survey-apps-script/Code.gs').readAsStringSync();
  RegExp pattern(String name) =>
      RegExp(RegExp('var $name = /(.+)/;').firstMatch(script)![1]!);

  final ids = [
    for (final section in surveyLikertSections)
      for (final item in section.items) item.id,
    for (final item in surveyBackground) item.id,
  ];

  test('題目 id 符合收件端格式且不重複', () {
    final idPattern = pattern('ID_PATTERN');
    expect(ids.where((id) => !idPattern.hasMatch(id)), isEmpty);
    expect(ids.toSet(), hasLength(ids.length));
    expect(
      ids.toSet().intersection({
        'respondent_hash',
        'submitted_at',
        'app_version',
      }),
      isEmpty,
    );
  });

  test('選項代碼符合收件端格式', () {
    final codePattern = pattern('CODE_PATTERN');
    final codes = [
      for (final item in surveyBackground)
        for (final option in item.options) option.code,
    ];
    expect(codes.where((code) => !codePattern.hasMatch(code)), isEmpty);
  });
}
