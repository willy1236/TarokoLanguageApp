// UTF-16 字數上限：計數與截斷要跟後端 JS `.length` 一致。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/shared/utils/utf16_length_limit.dart';

void main() {
  group('truncateUtf16', () {
    test('emoji 算 2，截斷不切在 emoji 中間', () {
      expect('😀'.length, 2);
      // 上限 3：「a😀」剛好 3，再加一個 emoji 超過，整個丟掉不留半個。
      expect(truncateUtf16('a😀😀', 3), 'a😀');
      expect(truncateUtf16('a😀😀', 4), 'a😀');
    });
  });

  group('Utf16LengthLimitingTextInputFormatter', () {
    const formatter = Utf16LengthLimitingTextInputFormatter(5);

    test('剩 1 單位時在中間插入 emoji（2 單位）：整顆不收，結尾保留', () {
      final old = TextEditingValue(
        text: 'abcd',
        selection: const TextSelection.collapsed(offset: 1),
      );
      final typed = TextEditingValue(
        text: 'a😀bcd',
        selection: const TextSelection.collapsed(offset: 3),
      );
      expect(formatter.formatEditUpdate(old, typed).text, 'abcd');
    });

    test('組字結束但文字不變（Gboard 拉丁字母）：截回上限內', () {
      final composing = TextEditingValue(
        text: 'abcdhello',
        selection: const TextSelection.collapsed(offset: 9),
        composing: const TextRange(start: 4, end: 9),
      );
      final committed = TextEditingValue(
        text: 'abcdhello',
        selection: const TextSelection.collapsed(offset: 9),
      );
      expect(formatter.formatEditUpdate(composing, committed).text, 'abcdh');
    });

    test('已滿時在中間組字後再打空白：組字內容與空白都不收', () {
      final composing = TextEditingValue(
        text: 'abxcde',
        selection: const TextSelection.collapsed(offset: 3),
        composing: const TextRange(start: 2, end: 3),
      );
      final typed = TextEditingValue(
        text: 'abx cde',
        selection: const TextSelection.collapsed(offset: 4),
      );
      expect(formatter.formatEditUpdate(composing, typed).text, 'abcde');
    });
  });
}
