// 契約工具自身的測試。
//
// 這層不驗任何端點，只驗「expectShape 會在該紅的時候紅、不該紅的時候不紅」，
// 以及 maskPii 遮罩後仍保留結構與型別（fixture 要能餵進 model.fromJson）。

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/helpers/contract.dart';

void main() {
  group('maskPii', () {
    test('遮罩個資但保留型別與結構', () {
      final masked = maskPii({
        'uid': 7,
        'email': 'real@gmail.com',
        'display_name': '真實姓名',
        'friend_code': 'ABCD1234',
        'nested': [
          {'email': 'other@gmail.com', 'keep': 'ok'},
        ],
      }) as Map<String, dynamic>;

      expect(masked['uid'], 7);
      expect(masked['email'], 'redacted@example.com');
      expect(masked['display_name'], '測試使用者');
      expect(masked['friend_code'], 'TESTCODE');
      expect((masked['nested'] as List).first['email'], 'redacted@example.com');
      expect((masked['nested'] as List).first['keep'], 'ok');
    });

    test('使用者產生的內容整欄換掉，不留真實發文', () {
      final masked = maskPii({
        'title': '官方活動整理｜布洛灣景觀復原行動',
        'body': '這是某位使用者真的發過的內文。',
        'content_md': '# 服務條款\n\n如有問題請來信 someone@gmail.com。',
      }) as Map<String, dynamic>;

      expect(masked['title'], '測試標題');
      expect(masked['body'], '測試內文');
      expect(masked['content_md'], '測試內文');
    });

    // 下面兩支用不在名單裡的欄位名，測的是兜底那層：
    // 後端哪天多回一個沒人想到的欄位，個資也不該漏出去。
    test('沒列在名單裡的欄位，內文裡的 email 仍會被遮', () {
      final masked = maskPii({
        'some_new_field': '有問題請來信 someone@gmail.com 與我們聯繫。',
      }) as Map<String, dynamic>;

      expect(masked['some_new_field'], contains('redacted@example.com'));
      expect(masked['some_new_field'], isNot(contains('someone@gmail.com')));
      // 只換掉 email 本身，其餘原樣保留。
      expect(masked['some_new_field'], contains('與我們聯繫'));
    });

    test('沒列在名單裡的欄位，內文裡的電話仍會被遮', () {
      final masked = maskPii({
        'some_new_field': '報名請撥 0912-345678',
      }) as Map<String, dynamic>;
      expect(masked['some_new_field'], '報名請撥 0900000000');
    });
  });
}
